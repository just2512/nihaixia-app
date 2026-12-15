package com.nihaisha.nihaisha_app

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class LocalAiMtpPolicyTest {
    // LiteRT-LM 0.20.1 classes are Java 25 bytecode (major version 69), so the
    // JDK 17 unit-test worker must not load SpeculativeDecodingConfig. The
    // fixed scalars are the entire lossless contract; engine construction is
    // covered by the Dart Native-boundary audit test.
    @Test
    fun enablesMtpWithLosslessAcceptance() {
        assertTrue(LocalAiMtpPolicy.enabled)
        assertEquals(0.0f, LocalAiMtpPolicy.acceptanceLenience, 0.0f)
    }
}
