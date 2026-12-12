package com.nihaisha.nihaisha_app

/** Formats the existing multi-turn recovery error without discarding the Native cause. */
internal object LocalAiInferenceErrorMessagePolicy {
    fun recoveredTurnFailure(error: Exception): String =
        "此前成功对话已恢复；当前请求执行状态未知，未自动重放。请确认后重新发送。原生错误：${error.message ?: error.javaClass.simpleName}"
}
