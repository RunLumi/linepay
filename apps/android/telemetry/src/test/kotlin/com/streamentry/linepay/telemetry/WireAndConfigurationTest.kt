package com.streamentry.linepay.telemetry

import com.google.gson.JsonParser
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class WireAndConfigurationTest {
    private fun vector() = JsonParser.parseString(
        javaClass.getResourceAsStream("/vector.json")!!.use { String(it.readBytes(), Charsets.UTF_8) },
    ).asJsonObject

    @Test fun sealReproducesTheSharedVectorByteForByte() {
        val v = vector()
        val configuration = TelemetryConfiguration.create("telemetry.example.com", v.get("key").asString, v.get("kid").asString, TelemetryEnvironment.PRODUCTION)!!
        assertEquals(v.get("aad").asString, String(TelemetryEnvelope.associatedData(configuration.keyId), Charsets.UTF_8))
        val nonce = Base64Url.decode(v.get("nonce").asString)!!
        val wire = TelemetryEnvelope.seal(v.get("plaintext").asString.toByteArray(Charsets.UTF_8), configuration, nonce)
        val outer = JsonParser.parseString(String(wire, Charsets.UTF_8)).asJsonObject
        assertEquals(1, outer.get("v").asInt)
        assertEquals(v.get("kid").asString, outer.get("kid").asString)
        assertEquals(v.get("nonce").asString, outer.get("nonce").asString)
        assertEquals(v.get("ciphertext").asString, outer.get("ciphertext").asString)
        assertEquals(setOf("v", "kid", "nonce", "ciphertext"), outer.keySet())
    }

    @Test fun everySealUsesAFreshNonce() {
        val configuration = vectorConfiguration()
        val a = JsonParser.parseString(String(TelemetryEnvelope.seal(byteArrayOf(1), configuration), Charsets.UTF_8)).asJsonObject
        val b = JsonParser.parseString(String(TelemetryEnvelope.seal(byteArrayOf(1), configuration), Charsets.UTF_8)).asJsonObject
        assertTrue(a.get("nonce").asString != b.get("nonce").asString)
        assertEquals(12, Base64Url.decode(a.get("nonce").asString)!!.size)
    }

    @Test fun oversizedPlaintextIsRefusedBeforeEncryption() {
        val failure = runCatching { TelemetryEnvelope.seal(ByteArray(TelemetryEnvelope.MAX_PLAINTEXT_BYTES + 1), vectorConfiguration()) }
        assertTrue(failure.isFailure)
    }

    @Test fun base64UrlRejectsStandardAlphabetAndOddLengths() {
        assertNull(Base64Url.decode(""))
        assertNull(Base64Url.decode("ab+/"))
        assertNull(Base64Url.decode("a"))
        assertNull(Base64Url.decode("ab cd"))
        assertArrayEquals(byteArrayOf(-5, -1), Base64Url.decode("-_8"))
        assertEquals("-_8", Base64Url.encode(byteArrayOf(-5, -1)))
    }

    @Test fun acceptsBareHostOriginAndFullIngestUrl() {
        val expected = "https://telemetry.runlumi.app/v1/ingest"
        for (endpoint in listOf("telemetry.runlumi.app", "https://telemetry.runlumi.app", "https://telemetry.runlumi.app/", "https://Telemetry.RunLumi.app/v1/ingest", " telemetry.runlumi.app ")) {
            assertEquals(endpoint, expected, TelemetryConfiguration.create(endpoint, VECTOR_KEY, "v1", TelemetryEnvironment.PRODUCTION)?.endpoint)
        }
    }

    @Test fun rejectsEveryInvalidEndpointKeyAndKeyId() {
        fun make(endpoint: String = "telemetry.example.com", key: String = VECTOR_KEY, kid: String = "v1") =
            TelemetryConfiguration.create(endpoint, key, kid, TelemetryEnvironment.PRODUCTION)
        assertNotNull(make())
        for (bad in listOf("", "http://telemetry.example.com", "ftp://telemetry.example.com", "https:/telemetry.example.com", "https://user@telemetry.example.com", "https://telemetry.example.com:8443", "https://telemetry.example.com/other", "https://telemetry.example.com/?q=1", "https://telemetry.example.com#x", "localhost", "https://", "https://exa mple.com", "https://-bad-.example.com")) {
            assertNull("endpoint $bad", make(endpoint = bad))
        }
        for (bad in listOf("", "short", VECTOR_KEY + "A", VECTOR_KEY.dropLast(1), VECTOR_KEY.replace('A', '+'), VECTOR_KEY.replace('A', '/'), "$VECTOR_KEY ===")) {
            assertNull("key shape", make(key = bad))
        }
        for (bad in listOf("", "has space", "dot.id", "x".repeat(33), "é")) {
            assertNull("kid $bad", make(kid = bad))
        }
        assertNotNull(make(kid = "x".repeat(32)))
        assertNotNull(make(key = "$VECTOR_KEY="))
    }

    @Test fun descriptionNeverContainsTheKey() {
        val text = vectorConfiguration().toString()
        assertFalse(text.contains(VECTOR_KEY))
        assertTrue(text.contains("<redacted>"))
    }

    @Test fun metadataIsLanguageOnlyAndShapeChecked() {
        assertEquals("pt", TelemetryMetadata.languageOnly("pt-BR"))
        assertEquals("zh", TelemetryMetadata.languageOnly("zh_Hant_TW"))
        assertEquals("en", TelemetryMetadata.languageOnly("EN"))
        assertNull(TelemetryMetadata.languageOnly(""))
        assertNull(TelemetryMetadata.languageOnly("e"))
        assertNull(TelemetryMetadata.languageOnly("english"))
        val meta = TelemetryMetadata.sanitized("1.1.1", "bad value", "phone", "pt-BR")
        assertEquals("pt", meta.locale)
        assertNull(meta.os)
        assertEquals("kotlin-linepay-1.0.0", meta.sdkVersion)
        assertEquals("14", TelemetryMetadata.osLabel("14", 34))
        assertEquals("13.0", TelemetryMetadata.osLabel("13.0.1", 33))
        assertEquals("sdk35", TelemetryMetadata.osLabel("VanillaIceCream", 35))
        assertEquals("sdk35", TelemetryMetadata.osLabel(null, 35))
        assertEquals("phone", TelemetryMetadata.deviceClass(411))
        assertEquals("tablet", TelemetryMetadata.deviceClass(600))
    }
}
