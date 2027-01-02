package com.nihaisha.nihaisha_app

/**
 * Classifies LiteRT-LM's prefill-too-long rejection.
 *
 * The App budget gate should keep every input inside the enforced 4096-token
 * window, but tokenizer/chat-template drift or a long restored transcript can
 * still surface `INVALID_ARGUMENT: Input token ids are too long` from Native.
 * That rejection happens before any model output exists, so it is a definitive
 * pre-dispatch input-budget failure: never report it as an execution-state
 * UNKNOWN, never switch backends, and never replay the turn.
 */
internal object LocalAiNativePrefillOverflowPolicy {
    const val code = "AI_INPUT_BUDGET_EXCEEDED"

    private val messageMarkers = listOf(
        "input token ids are too long",
        "exceeding the maximum number of tokens allowed"
    )

    fun isInputTooLong(error: Throwable): Boolean {
        val seen = java.util.Collections.newSetFromMap(
            java.util.IdentityHashMap<Throwable, Boolean>()
        )
        var current: Throwable? = error
        while (current != null && seen.add(current)) {
            val message = current.message?.lowercase().orEmpty()
            if (messageMarkers.any { message.contains(it) }) return true
            current = current.cause
        }
        return false
    }

    fun budgetExceptionFor(error: Throwable): LocalAiInputBudgetException? =
        if (!isInputTooLong(error)) null
        else LocalAiInputBudgetException(
            code,
            "本轮输入超出本地模型 4096 token 预算，未调用本地模型。" +
                "请精简问题/历史或重新开始对话后重试。"
        )
}
