package com.nihaisha.nihaisha_app

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class LocalAiMtpPolicyTest {
    @Test
    fun enablesMtpWithLosslessAcceptance() {
        assertTrue(LocalAiMtpPolicy.enabled)
        assertEquals(0.0f, LocalAiMtpPolicy.acceptanceLenience, 0.0f)
    }
}
