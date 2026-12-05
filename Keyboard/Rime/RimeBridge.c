// RimeBridge.c
// 写简 v0.3.0 — librime C API 的薄桥接层实现。
// 纯 C，只 include <rime_api.h> 与标准库，不依赖任何 iOS 头文件。

#include "RimeBridge.h"

#include <rime_api.h>

#include <stdlib.h>
#include <string.h>

// MARK: - 内部状态

static RimeApi* g_api = NULL;
static bool g_initialized = false;

// RefreshContext 拷出来的快照：下次刷新前先释放。
static char* g_preedit = NULL;
static int g_preedit_cursor = 0;
static char* g_commit_preview = NULL;
static bool g_is_composing = false;
static char** g_candidate_texts = NULL;
static char** g_candidate_comments = NULL;
static int g_candidate_count = 0;

static const char* kEmptyString = "";

// 空指针也安全：无内容时返回 ""。
static const char* safe_string(const char* s) {
    return s ? s : kEmptyString;
}

// 复制一个字符串；NULL 拷成 ""。
static char* copy_string(const char* s) {
    const char* src = safe_string(s);
    char* dst = (char*)malloc(strlen(src) + 1);
    if (!dst) {
        return NULL;
    }
    strcpy(dst, src);
    return dst;
}

// 释放上一次 RefreshContext 的快照。
static void free_snapshot(void) {
    free(g_preedit);
    g_preedit = NULL;
    free(g_commit_preview);
    g_commit_preview = NULL;
    if (g_candidate_texts) {
        for (int i = 0; i < g_candidate_count; i++) {
            free(g_candidate_texts[i]);
        }
        free(g_candidate_texts);
        g_candidate_texts = NULL;
    }
    if (g_candidate_comments) {
        for (int i = 0; i < g_candidate_count; i++) {
            free(g_candidate_comments[i]);
        }
        free(g_candidate_comments);
        g_candidate_comments = NULL;
    }
    g_candidate_count = 0;
    g_preedit_cursor = 0;
    g_is_composing = false;
}

// MARK: - 初始化 / 结束

bool RimeBridgeInitialize(const char* shared_dir, const char* user_dir) {
    if (g_initialized) {
        return true;
    }
    if (!shared_dir || !user_dir) {
        return false;
    }
    if (!g_api) {
        g_api = rime_get_api();
    }
    if (!g_api || !g_api->initialize) {
        return false;
    }
    RIME_STRUCT(RimeTraits, traits);
    traits.shared_data_dir = shared_dir;
    traits.user_data_dir = user_dir;
    traits.distribution_name = "XieJian";
    traits.distribution_code_name = "xiejian";
    traits.distribution_version = "0.3.0";
    traits.app_name = "rime.xiejian";
    traits.min_log_level = 2;
    traits.log_dir = "";
    // prebuilt_data_dir / staging_dir 留 NULL：
    // 默认 shared/build、user/build。
    g_api->initialize(&traits);
    g_initialized = true;
    return true;
}

void RimeBridgeFinalize(void) {
    if (!g_initialized) {
        return;
    }
    free_snapshot();
    if (g_api && g_api->finalize) {
        g_api->finalize();
    }
    g_initialized = false;
}

const char* RimeBridgeVersion(void) {
    if (g_api && g_api->get_version) {
        return safe_string(g_api->get_version());
    }
    return kEmptyString;
}

// MARK: - 会话

unsigned long RimeBridgeCreateSession(void) {
    if (!g_api || !g_api->create_session) {
        return 0;
    }
    return (unsigned long)g_api->create_session();
}

void RimeBridgeDestroySession(unsigned long session_id) {
    if (!g_api || !g_api->destroy_session || session_id == 0) {
        return;
    }
    g_api->destroy_session((RimeSessionId)session_id);
}

bool RimeBridgeProcessKey(unsigned long session_id, int keycode, int mask) {
    if (!g_api || !g_api->process_key || session_id == 0) {
        return false;
    }
    return g_api->process_key((RimeSessionId)session_id, keycode, mask) != 0;
}

bool RimeBridgeCommitComposition(unsigned long session_id) {
    if (!g_api || !g_api->commit_composition || session_id == 0) {
        return false;
    }
    return g_api->commit_composition((RimeSessionId)session_id) != 0;
}

void RimeBridgeClearComposition(unsigned long session_id) {
    if (!g_api || !g_api->clear_composition || session_id == 0) {
        return;
    }
    g_api->clear_composition((RimeSessionId)session_id);
}

bool RimeBridgeSelectCandidate(unsigned long session_id, unsigned long index) {
    if (!g_api || !g_api->select_candidate || session_id == 0) {
        return false;
    }
    return g_api->select_candidate((RimeSessionId)session_id, (size_t)index) != 0;
}

bool RimeBridgeDeleteCandidate(unsigned long session_id, unsigned long index) {
    if (!g_api || !g_api->delete_candidate || session_id == 0) {
        return false;
    }
    return g_api->delete_candidate((RimeSessionId)session_id, (size_t)index) != 0;
}

void RimeBridgeSetOption(unsigned long session_id, const char* option, bool value) {
    if (!g_api || !g_api->set_option || session_id == 0 || !option) {
        return;
    }
    g_api->set_option((RimeSessionId)session_id, option, value ? 1 : 0);
}

bool RimeBridgeSelectSchema(unsigned long session_id, const char* schema_id) {
    if (!g_api || !g_api->select_schema || session_id == 0 || !schema_id) {
        return false;
    }
    return g_api->select_schema((RimeSessionId)session_id, schema_id) != 0;
}

bool RimeBridgeCurrentSchemaIs(unsigned long session_id, const char* schema_id) {
    if (!g_api || !g_api->get_current_schema || session_id == 0 || !schema_id) {
        return false;
    }
    char current[256];
    current[0] = '\0';
    if (!g_api->get_current_schema((RimeSessionId)session_id, current, sizeof(current))) {
        return false;
    }
    return strcmp(current, schema_id) == 0;
}

bool RimeBridgeSyncUserData(void) {
    if (!g_api || !g_api->sync_user_data) {
        return false;
    }
    return g_api->sync_user_data() != 0;
}

bool RimeBridgeSetInput(unsigned long session_id, const char* input) {
    if (!g_api || !g_api->set_input || session_id == 0 || !input) {
        return false;
    }
    return g_api->set_input((RimeSessionId)session_id, input) != 0;
}

// MARK: - 上下文快照

bool RimeBridgeRefreshContext(unsigned long session_id, int max_candidates) {
    free_snapshot();
    if (!g_api || !g_api->get_context || !g_api->free_context || session_id == 0) {
        return false;
    }
    RIME_STRUCT(RimeContext, context);
    if (!g_api->get_context((RimeSessionId)session_id, &context)) {
        return false;
    }
    // 先把要留的拷出来，再 free_context（context 里的指针随之失效）。
    g_preedit = copy_string(context.composition.preedit);
    g_preedit_cursor = context.composition.cursor_pos;
    g_is_composing = context.composition.length > 0;
    g_commit_preview = copy_string(context.commit_text_preview);
    int count = context.menu.num_candidates;
    if (max_candidates < count) {
        count = max_candidates;
    }
    if (count < 0) {
        count = 0;
    }
    if (count > 0) {
        g_candidate_texts = (char**)calloc((size_t)count, sizeof(char*));
        g_candidate_comments = (char**)calloc((size_t)count, sizeof(char*));
        if (!g_candidate_texts || !g_candidate_comments) {
            free(g_candidate_texts);
            free(g_candidate_comments);
            g_candidate_texts = NULL;
            g_candidate_comments = NULL;
            count = 0;
        } else {
            for (int i = 0; i < count; i++) {
                g_candidate_texts[i] = copy_string(context.menu.candidates[i].text);
                g_candidate_comments[i] = copy_string(context.menu.candidates[i].comment);
            }
        }
    }
    g_candidate_count = count;
    g_api->free_context(&context);
    return true;
}

const char* RimeBridgePreedit(void) {
    return safe_string(g_preedit);
}

int RimeBridgePreeditCursor(void) {
    return g_preedit_cursor;
}

int RimeBridgeCandidateCount(void) {
    return g_candidate_count;
}

const char* RimeBridgeCandidateText(int index) {
    if (index < 0 || index >= g_candidate_count || !g_candidate_texts) {
        return kEmptyString;
    }
    return safe_string(g_candidate_texts[index]);
}

const char* RimeBridgeCandidateComment(int index) {
    if (index < 0 || index >= g_candidate_count || !g_candidate_comments) {
        return kEmptyString;
    }
    return safe_string(g_candidate_comments[index]);
}

const char* RimeBridgeCommitPreview(void) {
    return safe_string(g_commit_preview);
}

bool RimeBridgeIsComposing(void) {
    return g_is_composing;
}

// MARK: - 提交 / 输入串 / 光标

bool RimeBridgeGetCommitText(unsigned long session_id, char* buffer, size_t size) {
    if (!g_api || !g_api->get_commit || !g_api->free_commit ||
        session_id == 0 || !buffer || size == 0) {
        return false;
    }
    buffer[0] = '\0';
    RIME_STRUCT(RimeCommit, commit);
    if (!g_api->get_commit((RimeSessionId)session_id, &commit)) {
        return false;
    }
    bool ok = false;
    if (commit.text && commit.text[0] != '\0') {
        // 拷出 text 再 free_commit；截断时保证以 NUL 结尾。
        strncpy(buffer, commit.text, size - 1);
        buffer[size - 1] = '\0';
        ok = true;
    }
    g_api->free_commit(&commit);
    return ok;
}

const char* RimeBridgeGetInput(unsigned long session_id) {
    if (!g_api || !g_api->get_input || session_id == 0) {
        return kEmptyString;
    }
    return safe_string(g_api->get_input((RimeSessionId)session_id));
}

size_t RimeBridgeGetCaretPos(unsigned long session_id) {
    if (!g_api || !g_api->get_caret_pos || session_id == 0) {
        return 0;
    }
    return g_api->get_caret_pos((RimeSessionId)session_id);
}

void RimeBridgeSetCaretPos(unsigned long session_id, size_t pos) {
    if (!g_api || !g_api->set_caret_pos || session_id == 0) {
        return;
    }
    g_api->set_caret_pos((RimeSessionId)session_id, pos);
}
