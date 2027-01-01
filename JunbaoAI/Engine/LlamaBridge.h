//
//  LlamaBridge.h
//  JunbaoAI
//
//  llama.cpp 的 Objective-C++ 桥接层（对外暴露给 Swift）。
//  设计要点：
//   1. 只暴露最小必要接口，Swift 侧无需接触任何 C/C++ 类型；
//   2. 流式回调逐“完整 UTF-8 字符”下发，避免中文/emoji 被切成半个字；
//   3. 所有推理均在本机完成，本层不存在任何网络相关代码。
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// 流式输出回调：piece 为新增文本，finished 表示本次生成结束。
typedef void (^JBPieceHandler)(NSString *piece, BOOL finished);

@interface JBLlamaContext : NSObject

/// 创建上下文（不加载模型，仅记录配置）。
+ (nullable instancetype)createWithModelPath:(NSString *)modelPath
                                 contextSize:(int32_t)contextSize
                                   gpuLayers:(int32_t)gpuLayers
                                 threadCount:(int32_t)threadCount
                                   errorText:(NSString *_Nullable *_Nullable)errorText;

/// 加载 GGUF 模型到内存。
- (BOOL)loadModel:(NSString *_Nullable *_Nullable)errorText;

/// 是否已成功加载模型。
@property (nonatomic, readonly) BOOL loaded;

/// 上下文长度（tokens）。
@property (nonatomic, readonly) int32_t contextSize;

/// 上一次生成的 token 数。
@property (nonatomic, readonly) int32_t lastGeneratedTokenCount;

/// 上一次生成的速率（tokens / second）。
@property (nonatomic, readonly) double lastTokensPerSecond;

/// 上一次生成是否被 cancel 打断。
@property (nonatomic, readonly) BOOL lastGenerationCancelled;

/// 同步流式生成（请在后台队列调用）。
/// @return YES 表示正常结束；NO 表示解码出错，可通过 lastErrorText 查看原因。
- (BOOL)generateWithPrompt:(NSString *)prompt
              maxNewTokens:(int32_t)maxNewTokens
               temperature:(float)temperature
                      topK:(int32_t)topK
                      topP:(float)topP
             repeatPenalty:(float)repeatPenalty
           repetitionLastN:(int32_t)repetitionLastN
             stopSequences:(NSArray<NSString *> *)stopSequences
                   onPiece:(JBPieceHandler)onPiece;

/// 请求取消当前生成（线程安全，可从任意线程调用）。
- (void)cancel;

/// 释放模型与上下文。
- (void)unload;

/// 最近一次错误描述（中文）。
@property (nonatomic, copy, readonly, nullable) NSString *lastErrorText;

@end

NS_ASSUME_NONNULL_END
