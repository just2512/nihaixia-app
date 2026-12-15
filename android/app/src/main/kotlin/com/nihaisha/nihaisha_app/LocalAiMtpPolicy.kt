package com.nihaisha.nihaisha_app

import com.google.ai.edge.litertlm.SpeculativeDecodingConfig
import com.google.ai.edge.litertlm.SpeculativeDecodingMode

/**
 * Lossless multi-token prediction for the fixed Gemma 4 E4B runtime.
 *
 * LiteRT-LM's acceptance lenience must remain zero: any positive value changes
 * the output distribution and is therefore not permitted by this app's quality
 * contract.
 */
internal object LocalAiMtpPolicy {
    val engineConfig = SpeculativeDecodingConfig(
        mode = SpeculativeDecodingMode.ON,
        lenience = 0.0f
    )
}
