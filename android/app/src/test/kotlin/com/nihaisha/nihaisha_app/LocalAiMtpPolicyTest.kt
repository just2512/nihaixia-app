package com.nihaisha.nihaisha_app

import com.google.ai.edge.litertlm.SpeculativeDecodingMode
import org.junit.Assert.assertEquals
import org.junit.Test

class LocalAiMtpPolicyTest {
    @Test
    fun enablesMtpWithLosslessAcceptance() {
        assertEquals(SpeculativeDecodingMode.ON, LocalAiMtpPolicy.engineConfig.mode)
        assertEquals(0.0f, LocalAiMtpPolicy.engineConfig.lenience ?: 0.0f, 0.0f)
    }
}
