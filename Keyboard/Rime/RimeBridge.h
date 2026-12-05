// RimeBridge.h
// 写简 v0.3.0 — librime C API 的薄桥接层。
// 纯 C，不依赖任何 iOS 头文件；Swift 侧通过 bridging header 调用。
// 所有返回 const char* 的函数永不返回 NULL（无内容时返回 ""）。

#ifndef XIEJIAN_RIME_BRIDGE_H
#define XIEJIAN_RIME_BRIDGE_H

#include <stdbool.h>
#include <stddef.h>

#ifdef __cplusplus
extern "C" {
#endif

/// 初始化 librime。shared_dir / user_dir 是 Rime 数据目录与用户目录。
/// 成功返回 true；重复调用返回上一次的结果。
bool RimeBridgeInitialize(const char* shared_dir, const char* user_dir);

/// 结束 librime。
void RimeBridgeFinalize(void);

/// librime 版本号（api->get_version() 的静态字符串）。
const char* RimeBridgeVersion(void);

/// 建一个输入会话，返回会话 id；失败返回 0。
unsigned long RimeBridgeCreateSession(void);

/// 销毁一个输入会话。
void RimeBridgeDestroySession(unsigned long session_id);

/// 把一个键（X11 keysym，mask 传 0）送进会话。
bool RimeBridgeProcessKey(unsigned long session_id, int keycode, int mask);

/// 提交当前输入（commit_composition）。
bool RimeBridgeCommitComposition(unsigned long session_id);

/// 清空当前输入。
void RimeBridgeClearComposition(unsigned long session_id);

/// 选中第 index 个候选。
bool RimeBridgeSelectCandidate(unsigned long session_id, unsigned long index);

/// 删除第 index 个候选（降权/删词）。
bool RimeBridgeDeleteCandidate(unsigned long session_id, unsigned long index);

/// 设置会话选项（如 "emoji"）。
void RimeBridgeSetOption(unsigned long session_id, const char* option, bool value);

/// 切换方案。
bool RimeBridgeSelectSchema(unsigned long session_id, const char* schema_id);

/// 当前方案是不是 schema_id。
bool RimeBridgeCurrentSchemaIs(unsigned long session_id, const char* schema_id);

/// 同步用户数据（自学习数据落盘）。
bool RimeBridgeSyncUserData(void);

/// 直接设置原始输入串（邻键纠错的 scratch session 用）。
bool RimeBridgeSetInput(unsigned long session_id, const char* input);

/// 读一次 get_context，把 preedit / 候选 / 提交预览拷进内部静态存储，
/// 再 free_context。下次调用先释放旧的。候选只取前 max_candidates 个。
bool RimeBridgeRefreshContext(unsigned long session_id, int max_candidates);

/// 上次 RefreshContext 读到的 preedit；无输入时返回 ""。
const char* RimeBridgePreedit(void);

/// 上次 RefreshContext 读到的 preedit 光标位置。
int RimeBridgePreeditCursor(void);

/// 上次 RefreshContext 读到的候选数。
int RimeBridgeCandidateCount(void);

/// 第 index 个候选的文本；越界返回 ""。
const char* RimeBridgeCandidateText(int index);

/// 第 index 个候选的注释；越界返回 ""。
const char* RimeBridgeCandidateComment(int index);

/// 上次 RefreshContext 读到的提交预览；没有返回 ""。
const char* RimeBridgeCommitPreview(void);

/// 是否正在输入（composition.length > 0）。
bool RimeBridgeIsComposing(void);

/// 取出待提交的文本拷进 buffer（get_commit 后 free_commit）。
/// 无提交时返回 false。
bool RimeBridgeGetCommitText(unsigned long session_id, char* buffer, size_t size);

/// 原始输入串。借来的指针，调用方立即拷贝。
const char* RimeBridgeGetInput(unsigned long session_id);

/// 原始输入串里的光标位置。
size_t RimeBridgeGetCaretPos(unsigned long session_id);

/// 设置原始输入串里的光标位置。
void RimeBridgeSetCaretPos(unsigned long session_id, size_t pos);

#ifdef __cplusplus
}
#endif

#endif  // XIEJIAN_RIME_BRIDGE_H
