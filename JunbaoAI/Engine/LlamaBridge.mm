//
//  LlamaBridge.mm
//  JunbaoAI
//
//  llama.cpp 的 Objective-C++ 封装实现。
//
//  设计说明：
//   1. 端侧推理：全部计算通过 llama.cpp 的 C API 在本机完成，本文件不含任何网络调用；
//   2. 每次生成都会新建一个 llama_context（KV Cache 天然干净），生成结束立即释放，
//      因此“每轮都重新喂完整历史”的对话场景下行为最稳定；
//   3. 多版本兼容：较新的 llama.cpp 把分词/转文本等 API 的首参从
//      `const llama_model *` 换成了 `const llama_vocab *`，且部分函数参数个数有变化。
//      下面的 SFINAE 兼容层会自动适配，业务代码无需关心版本差异；
//   4. 流式输出按“完整 UTF-8 字符”切分下发，避免中文与 emoji 出现半个字。
//

#import "LlamaBridge.h"

#include <atomic>
#include <string>
#include <vector>
#include <cstring>

#include "llama.h"

namespace {

// ---------------------------------------------------------------------------
// 版本兼容层
// ---------------------------------------------------------------------------

/// 新版 llama.cpp 使用 llama_vocab 作为分词相关 API 的首参，旧版直接使用 llama_model。
template <typename T>
static auto jb_vocab_of(T *model, int) -> decltype(llama_model_get_vocab(model)) {
    return llama_model_get_vocab(model);
}

template <typename T>
static llama_model *jb_vocab_of(T *model, long) {
    return model;
}

/// llama_backend_init 在不同版本里参数个数不同（无参 / 一个 bool）。
template <typename T = void>
static auto jb_backend_init(int) -> decltype(llama_backend_init(), void()) {
    llama_backend_init();
}

template <typename T = void>
static void jb_backend_init(long) {
    llama_backend_init(true);
}

/// llama_token_to_piece 的 lstrip / special 参数在旧版本中不存在。
template <typename V>
static auto jb_token_to_piece(V vocab, llama_token token, char *buf, int32_t len, int)
    -> decltype(llama_token_to_piece(vocab, token, buf, len, 0, true)) {
    return llama_token_to_piece(vocab, token, buf, len, 0, true);
}

template <typename V>
static auto jb_token_to_piece(V vocab, llama_token token, char *buf, int32_t len, long)
    -> decltype(llama_token_to_piece(vocab, token, buf, len)) {
    return llama_token_to_piece(vocab, token, buf, len);
}

/// 模型加载：旧版 llama_load_model_from_file，新版 llama_model_load_from_file。
template <typename P>
static auto jb_load_model(const char *path, P params, int)
    -> decltype(llama_load_model_from_file(path, params)) {
    return llama_load_model_from_file(path, params);
}

template <typename P>
static auto jb_load_model(const char *path, P params, long)
    -> decltype(llama_model_load_from_file(path, params)) {
    return llama_model_load_from_file(path, params);
}

/// 上下文创建：旧版 llama_new_context_with_model，新版 llama_init_from_model。
template <typename M, typename P>
static auto jb_new_context(M *model, P params, int)
    -> decltype(llama_new_context_with_model(model, params)) {
    return llama_new_context_with_model(model, params);
}

template <typename M, typename P>
static auto jb_new_context(M *model, P params, long)
    -> decltype(llama_init_from_model(model, params)) {
    return llama_init_from_model(model, params);
}

/// 模型释放：旧版 llama_free_model，新版 llama_model_free。
template <typename M>
static auto jb_free_model(M *model, int) -> decltype(llama_free_model(model), void()) {
    llama_free_model(model);
}

template <typename M>
static auto jb_free_model(M *model, long) -> decltype(llama_model_free(model), void()) {
    llama_model_free(model);
}

/// 重复惩罚采样器：新版签名为 (penalty_last_n, repeat, freq, present) 四个参数；
/// 更老的版本参数个数不同，此时自动退化为 nullptr（跳过惩罚，不影响其它采样器）。
template <typename T = void>
static auto jb_penalties(int32_t lastN, float repeat, int)
    -> decltype(llama_sampler_init_penalties(lastN, repeat, 0.0f, 0.0f)) {
    return llama_sampler_init_penalties(lastN, repeat, 0.0f, 0.0f);
}

template <typename T = void>
static llama_sampler *jb_penalties(int32_t lastN, float repeat, long) {
    (void)lastN;
    (void)repeat;
    return nullptr;
}

// ---------------------------------------------------------------------------
// UTF-8 工具
// ---------------------------------------------------------------------------

/// 返回 bytes 中“最后一个完整 UTF-8 字符”结束位置，用于避免半个汉字被下发。
static NSUInteger JBValidUTF8PrefixLength(const uint8_t *bytes, NSUInteger length) {
    if (length == 0) {
        return 0;
    }
    NSUInteger index = length;
    NSUInteger scanned = 0;
    while (index > 0 && scanned < 4) {
        index -= 1;
        scanned += 1;
        const uint8_t byte = bytes[index];
        if ((byte & 0x80) == 0x00) {
            return index + 1;
        }
        if ((byte & 0xC0) == 0xC0) {
            NSUInteger need = 2;
            if ((byte & 0xF0) == 0xE0) {
                need = 3;
            } else if ((byte & 0xF8) == 0xF0) {
                need = 4;
            }
            if (index + need <= length) {
                return length;
            }
            return index;
        }
    }
    return length;
}

}  // namespace

// ---------------------------------------------------------------------------
// JBLlamaContext
// ---------------------------------------------------------------------------

@interface JBLlamaContext () {
    llama_model *_model;
    int32_t _ctxSize;
    int32_t _gpuLayers;
    int32_t _threads;
    NSString *_modelPath;
    std::atomic<bool> _cancelled;
    int32_t _lastTokenCount;
    double _lastTPS;
    BOOL _wasCancelled;
    NSString *_lastErr;
}
@end

@implementation JBLlamaContext

+ (nullable instancetype)createWithModelPath:(NSString *)modelPath
                                 contextSize:(int32_t)contextSize
                                   gpuLayers:(int32_t)gpuLayers
                                 threadCount:(int32_t)threadCount
                                   errorText:(NSString *_Nullable *_Nullable)errorText {
    if (modelPath.length == 0) {
        if (errorText) {
            *errorText = @"模型路径为空";
        }
        return nil;
    }
    JBLlamaContext *context = [[JBLlamaContext alloc] init];
    context->_modelPath = [modelPath copy];
    context->_ctxSize = contextSize > 0 ? contextSize : 2048;
    context->_gpuLayers = gpuLayers;
    context->_threads = threadCount > 0 ? threadCount : 4;
    context->_cancelled.store(false);
    return context;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _model = NULL;
        _ctxSize = 2048;
        _gpuLayers = 0;
        _threads = 4;
        _cancelled.store(false);
        _lastTokenCount = 0;
        _lastTPS = 0;
        _wasCancelled = NO;
    }
    return self;
}

- (void)dealloc {
    [self unload];
}

// MARK: - 只读属性

- (BOOL)loaded {
    return _model != NULL;
}

- (int32_t)contextSize {
    return _ctxSize;
}

- (int32_t)lastGeneratedTokenCount {
    return _lastTokenCount;
}

- (double)lastTokensPerSecond {
    return _lastTPS;
}

- (BOOL)lastGenerationCancelled {
    return _wasCancelled;
}

- (NSString *)lastErrorText {
    return _lastErr;
}

// MARK: - 模型加载与释放

- (BOOL)loadModel:(NSString **_Nullable *_Nullable)errorText {
    if (_model != NULL) {
        return YES;
    }
    if (_modelPath.length == 0 || ![[NSFileManager defaultManager] fileExistsAtPath:_modelPath]) {
        _lastErr = @"沙盒中找不到模型文件";
        if (errorText) {
            *errorText = _lastErr;
        }
        return NO;
    }

    jb_backend_init(0);

    llama_model_params params = llama_model_default_params();
    params.n_gpu_layers = _gpuLayers;
    params.use_mmap = true;

    _model = jb_load_model([_modelPath UTF8String], params, 0);
    if (_model == NULL) {
        _lastErr = [NSString stringWithFormat:@"llama.cpp 无法加载模型（context=%d, gpuLayers=%d）",
                    _ctxSize, _gpuLayers];
        if (errorText) {
            *errorText = _lastErr;
        }
        return NO;
    }
    return YES;
}

- (void)unload {
    if (_model != NULL) {
        jb_free_model(_model, 0);
        _model = NULL;
    }
}

- (void)cancel {
    _cancelled.store(true);
}

// MARK: - 生成

- (BOOL)generateWithPrompt:(NSString *)prompt
              maxNewTokens:(int32_t)maxNewTokens
               temperature:(float)temperature
                      topK:(int32_t)topK
                      topP:(float)topP
             repeatPenalty:(float)repeatPenalty
           repetitionLastN:(int32_t)repetitionLastN
             stopSequences:(NSArray<NSString *> *)stopSequences
                   onPiece:(JBPieceHandler)onPiece {

    _cancelled.store(false);
    _lastTokenCount = 0;
    _lastTPS = 0;
    _wasCancelled = NO;

    if (_model == NULL) {
        _lastErr = @"模型尚未加载";
        if (onPiece) {
            onPiece(@"", YES);
        }
        return NO;
    }

    // repeatPenalty / repetitionLastN 通过 jb_penalties 兼容层接入采样链：
    // 新版 llama.cpp 生效，老版本自动跳过，不会因签名差异导致编译失败。

    auto vocab = jb_vocab_of(_model, 0);

    // 1) 新建上下文
    llama_context_params cparams = llama_context_default_params();
    cparams.n_ctx = (uint32_t)_ctxSize;
    cparams.n_batch = 256;
    cparams.n_threads = (uint32_t)_threads;
    cparams.n_threads_batch = (uint32_t)_threads;

    llama_context *ctx = jb_new_context(_model, cparams, 0);
    if (ctx == NULL) {
        _lastErr = @"分配推理上下文失败（可用内存不足）";
        if (onPiece) {
            onPiece(@"", YES);
        }
        return NO;
    }

    // 2) 分词
    const char *promptCString = [prompt UTF8String];
    const std::string promptText(promptCString != NULL ? promptCString : "");
    int32_t capacity = (int32_t)promptText.size() + 64;
    std::vector<llama_token> promptTokens((size_t)capacity);
    int32_t nPrompt = llama_tokenize(vocab,
                                     promptText.c_str(),
                                     (int32_t)promptText.size(),
                                     promptTokens.data(),
                                     capacity,
                                     false,
                                     true);
    if (nPrompt < 0) {
        capacity = -nPrompt;
        promptTokens.resize((size_t)capacity);
        nPrompt = llama_tokenize(vocab,
                                 promptText.c_str(),
                                 (int32_t)promptText.size(),
                                 promptTokens.data(),
                                 capacity,
                                 false,
                                 true);
    }

    if (nPrompt <= 0) {
        llama_free(ctx);
        _lastErr = @"提示词分词失败";
        if (onPiece) {
            onPiece(@"", YES);
        }
        return NO;
    }

    // 历史过长时保留最新的一段，确保留给生成的空间
    const int32_t reserveForGeneration = maxNewTokens > 0 ? maxNewTokens : 256;
    const int32_t maxPromptTokens = _ctxSize - reserveForGeneration - 8;
    if (maxPromptTokens > 8 && nPrompt > maxPromptTokens) {
        const int32_t drop = nPrompt - maxPromptTokens;
        promptTokens.erase(promptTokens.begin(), promptTokens.begin() + drop);
        nPrompt = maxPromptTokens;
    }

    // 3) 预填充
    BOOL decodeFailed = NO;
    int32_t nPast = 0;
    llama_batch prefill = llama_batch_init(256, 0, 1);
    for (int32_t offset = 0; offset < nPrompt; offset += 256) {
        int32_t n = 0;
        for (int32_t i = offset; i < nPrompt && n < 256; i++, n++) {
            prefill.token[n] = promptTokens[(size_t)i];
            prefill.pos[n] = i;
            prefill.n_seq_id[n] = 1;
            prefill.seq_id[n][0] = 0;
            prefill.logits[n] = 0;
        }
        prefill.logits[n - 1] = 1;
        prefill.n_tokens = n;
        if (llama_decode(ctx, prefill) != 0) {
            decodeFailed = YES;
            break;
        }
        nPast = offset + n;
    }
    llama_batch_free(prefill);

    if (decodeFailed) {
        llama_free(ctx);
        _lastErr = @"提示词解码失败（可能超出上下文长度）";
        if (onPiece) {
            onPiece(@"", YES);
        }
        return NO;
    }

    // 4) 采样链
    llama_sampler_chain_params sparams = llama_sampler_chain_default_params();
    llama_sampler *smpl = llama_sampler_chain_init(sparams);
    llama_sampler *penalties = jb_penalties(repetitionLastN > 0 ? repetitionLastN : 64,
                                            repeatPenalty > 0.0f ? repeatPenalty : 1.1f,
                                            0);
    if (penalties != nullptr) {
        llama_sampler_chain_add(smpl, penalties);
    }
    llama_sampler_chain_add(smpl, llama_sampler_init_top_k(topK > 0 ? topK : 40));
    llama_sampler_chain_add(smpl, llama_sampler_init_top_p(topP > 0.0f ? topP : 0.9f, 1));
    llama_sampler_chain_add(smpl, llama_sampler_init_temp(temperature > 0.0f ? temperature : 0.7f));
    llama_sampler_chain_add(smpl, llama_sampler_init_dist(0xFFFFFFFFu) /* 等价于 LLAMA_DEFAULT_SEED，避免上游宏改名 */);

    // 5) 停止词
    std::vector<std::string> stopTexts;
    for (NSString *stop in stopSequences) {
        if (stop.length > 0) {
            const char *c = [stop UTF8String];
            if (c != NULL) {
                stopTexts.push_back(std::string(c));
            }
        }
    }

    std::vector<llama_token> stopTokens;
    const char *imEnd = "<|im_end|>";
    const int32_t imEndLen = static_cast<int32_t>(strlen(imEnd));
    int32_t probeCount = llama_tokenize(vocab, imEnd, imEndLen, NULL, 0, false, true);
    if (probeCount > 0) {
        std::vector<llama_token> probe((size_t)probeCount);
        if (llama_tokenize(vocab, imEnd, imEndLen, probe.data(), probeCount, false, true) == probeCount) {
            for (llama_token token : probe) {
                stopTokens.push_back(token);
            }
        }
    }

    auto emit = [&](const std::string &text) {
        if (text.empty() || !onPiece) {
            return;
        }
        NSString *piece = [[NSString alloc] initWithBytes:text.data()
                                                    length:text.size()
                                                  encoding:NSUTF8StringEncoding];
        if (piece.length > 0) {
            onPiece(piece, NO);
        }
    };

    // 6) 逐 token 生成
    const NSTimeInterval startedAt = [NSDate timeIntervalSinceReferenceDate];
    std::string pending;
    BOOL stopped = NO;
    int32_t generated = 0;
    llama_batch single = llama_batch_init(1, 0, 1);

    for (generated = 0; generated < reserveForGeneration; generated++) {
        if (_cancelled.load()) {
            _wasCancelled = YES;
            break;
        }

        llama_token token = llama_sampler_sample(smpl, ctx, -1);
        llama_sampler_accept(smpl, token);

        if (llama_token_is_eog(vocab, token)) {
            stopped = YES;
            break;
        }

        BOOL isStopToken = NO;
        for (llama_token stopToken : stopTokens) {
            if (stopToken == token) {
                isStopToken = YES;
                break;
            }
        }
        if (isStopToken) {
            stopped = YES;
            break;
        }

        char buffer[256];
        int32_t written = jb_token_to_piece(vocab, token, buffer, (int32_t)sizeof(buffer), 0);
        if (written > 0) {
            pending.append(buffer, (size_t)written);
        } else if (written < 0) {
            std::vector<char> large((size_t)(-written) + 8);
            int32_t retry = jb_token_to_piece(vocab, token, large.data(), (int32_t)large.size(), 0);
            if (retry > 0) {
                pending.append(large.data(), (size_t)retry);
            }
        }

        // 停止词优先：命中则丢弃停止词及其之后的全部内容
        BOOL hitStopText = NO;
        for (const std::string &stopText : stopTexts) {
            const size_t position = pending.find(stopText);
            if (position != std::string::npos) {
                emit(pending.substr(0, position));
                pending.clear();
                hitStopText = YES;
                break;
            }
        }
        if (hitStopText) {
            stopped = YES;
            break;
        }

        const NSUInteger validLength = JBValidUTF8PrefixLength((const uint8_t *)pending.data(),
                                                               pending.size());
        if (validLength > 0) {
            emit(pending.substr(0, validLength));
            pending.erase(0, validLength);
        }

        // 上下文即将写满：优雅收尾，避免 llama_decode 报错中断
        if (nPast >= _ctxSize - 1) {
            stopped = YES;
            break;
        }

        single.token[0] = token;
        single.pos[0] = nPast;
        single.n_seq_id[0] = 1;
        single.seq_id[0][0] = 0;
        single.logits[0] = 1;
        single.n_tokens = 1;
        if (llama_decode(ctx, single) != 0) {
            decodeFailed = YES;
            break;
        }
        nPast += 1;
    }

    // 收尾：把仍然合法但未下发的字节吐出
    if (!stopped && !pending.empty()) {
        const NSUInteger validLength = JBValidUTF8PrefixLength((const uint8_t *)pending.data(),
                                                               pending.size());
        if (validLength > 0) {
            emit(pending.substr(0, validLength));
        }
    }

    llama_batch_free(single);
    llama_sampler_free(smpl);
    llama_free(ctx);

    const NSTimeInterval elapsed = [NSDate timeIntervalSinceReferenceDate] - startedAt;
    _lastTokenCount = generated;
    if (elapsed > 0.0001 && generated > 0) {
        _lastTPS = (double)generated / elapsed;
    }

    if (decodeFailed) {
        _lastErr = @"生成过程中解码失败";
    }

    if (onPiece) {
        onPiece(@"", YES);
    }
    return !decodeFailed;
}

@end
