package com.streamentry.linepay.telemetry

import java.security.SecureRandom
import javax.crypto.Cipher
import javax.crypto.spec.GCMParameterSpec
import javax.crypto.spec.SecretKeySpec

/** The factory wire format: AES-256-GCM over the clear-text batch, with the key id and route bound in as AAD. */
internal object TelemetryEnvelope {
    const val MAX_PLAINTEXT_BYTES = 16 * 1024
    private const val NONCE_BYTES = 12
    private const val TAG_BITS = 128
    private val random = SecureRandom()

    fun associatedData(keyId: String): ByteArray = "telemetry:v1:$keyId:POST:/v1/ingest".toByteArray(Charsets.UTF_8)

    /**
     * The nonce parameter exists so the published test vector can be reproduced. Production callers use
     * the default, which draws a fresh random nonce for every call.
     */
    fun seal(
        plaintext: ByteArray,
        configuration: TelemetryConfiguration,
        nonce: ByteArray = ByteArray(NONCE_BYTES).also(random::nextBytes),
    ): ByteArray {
        require(plaintext.size <= MAX_PLAINTEXT_BYTES) { "payload too large" }
        require(nonce.size == NONCE_BYTES) { "nonce must be 12 bytes" }
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE, SecretKeySpec(configuration.keyBytes, "AES"), GCMParameterSpec(TAG_BITS, nonce))
        cipher.updateAAD(associatedData(configuration.keyId))
        val sealed = cipher.doFinal(plaintext)
        val json = "{\"v\":1,\"kid\":\"${configuration.keyId}\",\"nonce\":\"${Base64Url.encode(nonce)}\",\"ciphertext\":\"${Base64Url.encode(sealed)}\"}"
        return json.toByteArray(Charsets.UTF_8)
    }
}
