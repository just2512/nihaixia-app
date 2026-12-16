package com.nihaisha.nihaisha_app

import com.google.ai.edge.litertlm.SpeculativeDecodingConfig
import com.google.ai.edge.litertlm.SpeculativeDecodingMode

/**
 * Lossless multi-token prediction for the fixed Gemma 4 E4B runtime.
 *
 * Keep the policy values independent of LiteRT-LM classes so the policy test
 * can execute on the repository's JDK 17 JVM test runtime. The external runtime
 * config is constructed only when MainActivity creates an E4B Engine.
 */
internal object LocalAiMtpPolicy {
    const val enabled: Boolean = true
    const val acceptanceLenience: Float = 0.0f

    fun createEngineConfig(): SpeculativeDecodingConfig =
        SpeculativeDecodingConfig(
            mode = if (enabled) SpeculativeDecodingMode.ON else SpeculativeDecodingMode.OFF,
            lenience = acceptanceLenience
        )
}
