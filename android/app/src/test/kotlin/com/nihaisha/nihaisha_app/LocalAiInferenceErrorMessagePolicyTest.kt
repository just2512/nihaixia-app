package com.nihaisha.nihaisha_app

import org.junit.Assert.assertEquals
import org.junit.Test

class LocalAiInferenceErrorMessagePolicyTest {
    @Test
    fun includesOriginalNativeExceptionMessage() {
        val message = LocalAiInferenceErrorMessagePolicy.recoveredTurnFailure(
            IllegalStateException("LiteRT native send failed")
        )

        assertEquals(
            "此前成功对话已恢复；当前请求执行状态未知，未自动重放。请确认后重新发送。原生错误：LiteRT native send failed",
            message
        )
    }

    @Test
    fun fallsBackToExceptionTypeWhenNativeMessageIsMissing() {
        val message = LocalAiInferenceErrorMessagePolicy.recoveredTurnFailure(
            IllegalStateException()
        )

        assertEquals(
            "此前成功对话已恢复；当前请求执行状态未知，未自动重放。请确认后重新发送。原生错误：IllegalStateException",
            message
        )
    }
}
