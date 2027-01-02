package com.nihaisha.nihaisha_app

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class LocalAiNativePrefillOverflowPolicyTest {
    @Test
    fun detectsNativeTooLongPrefillMessage() {
        val error = IllegalArgumentException(
            "INVALID_ARGUMENT: Input token ids are too long. " +
                "Exceeding the maximum number of tokens allowed: 4242 >= 4096"
        )
        assertTrue(LocalAiNativePrefillOverflowPolicy.isInputTooLong(error))
    }

    @Test
    fun detectsWrappedCauseAndSecondaryMarker() {
        val wrapped = IllegalStateException(
            "多轮推理失败，CPU 引擎/历史恢复未完成",
            RuntimeException("Exceeding the maximum number of tokens allowed: 4100 >= 4096")
        )
        assertTrue(LocalAiNativePrefillOverflowPolicy.isInputTooLong(wrapped))
    }

    @Test
    fun ignoresUnrelatedErrors() {
        assertFalse(
            LocalAiNativePrefillOverflowPolicy.isInputTooLong(
                IllegalStateException("状态码: 7")
            )
        )
        assertFalse(
            LocalAiNativePrefillOverflowPolicy.isInputTooLong(
                IllegalArgumentException("输入超出限制")
            )
        )
        assertNull(
            LocalAiNativePrefillOverflowPolicy.budgetExceptionFor(
                IllegalStateException("其他错误")
            )
        )
    }

    @Test
    fun mapsToDefinitiveBudgetRejectionWithoutRawNativeText() {
        val budget = LocalAiNativePrefillOverflowPolicy.budgetExceptionFor(
            IllegalArgumentException(
                "INVALID_ARGUMENT: Input token ids are too long. " +
                    "Exceeding the maximum number of tokens allowed: 4242 >= 4096"
            )
        )
        assertNotNull(budget)
        assertEquals("AI_INPUT_BUDGET_EXCEEDED", budget!!.code)
        assertTrue(budget.message!!.contains("4096 token 预算"))
        assertTrue(budget.message!!.contains("未调用本地模型"))
        assertFalse(budget.message!!.contains("INVALID_ARGUMENT"))
        assertFalse(budget.message!!.contains("4242"))
    }
}
