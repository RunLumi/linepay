package com.streamentry.linepay.telemetry

import java.io.IOException
import javax.crypto.Cipher
import javax.crypto.spec.GCMParameterSpec
import javax.crypto.spec.SecretKeySpec

/** The public cross-language test vector key (sdk/protocol/vector.json). Never a real key. */
const val VECTOR_KEY = "AAECAwQFBgcICQoLDA0ODxAREhMUFRYXGBkaGxwdHh8"

fun vectorConfiguration(
    kid: String = "vector",
    environment: TelemetryEnvironment = TelemetryEnvironment.DEVELOPMENT,
): TelemetryConfiguration =
    requireNotNull(TelemetryConfiguration.create("https://telemetry.example.com", VECTOR_KEY, kid, environment))

class MemoryStorage(var state: TelemetryState = TelemetryState()) : TelemetryStorage {
    var saves = 0
    var clears = 0
    var failSaves = false
    override fun load(): TelemetryState = state
    override fun save(state: TelemetryState) {
        if (failSaves) throw IOException("disk full")
        saves += 1
        this.state = state
    }
    override fun clear() {
        clears += 1
        state = TelemetryState()
    }
}

class FakeTransport : TelemetryTransport {
    val sent = mutableListOf<ByteArray>()
    val endpoints = mutableListOf<String>()
    var cancels = 0
    var responses = ArrayDeque<TelemetryResponse>()
    var failure: Exception? = null
    /** Runs in the middle of a request, to simulate the user acting while it is in flight. */
    var duringSend: () -> Unit = {}

    override fun send(body: ByteArray, endpoint: String): TelemetryResponse {
        sent += body
        endpoints += endpoint
        duringSend()
        failure?.let { throw it }
        return responses.removeFirstOrNull() ?: TelemetryResponse(202)
    }

    override fun cancel() {
        cancels += 1
    }

    /** Decrypts what was sent, the way the service does, and returns the inner JSON. */
    fun plaintext(index: Int, configuration: TelemetryConfiguration = vectorConfiguration()): String {
        val outer = com.google.gson.JsonParser.parseString(String(sent[index], Charsets.UTF_8)).asJsonObject
        val nonce = Base64Url.decode(outer.get("nonce").asString)!!
        val sealed = Base64Url.decode(outer.get("ciphertext").asString)!!
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.DECRYPT_MODE, SecretKeySpec(configuration.keyBytes, "AES"), GCMParameterSpec(128, nonce))
        cipher.updateAAD(TelemetryEnvelope.associatedData(configuration.keyId))
        return String(cipher.doFinal(sealed), Charsets.UTF_8)
    }
}

class ManualScheduler : TelemetryScheduler {
    class Entry(val delay: Double, val task: Runnable) {
        var cancelled = false
    }

    val timers = mutableListOf<Entry>()
    val immediate = mutableListOf<Runnable>()

    override fun schedule(delaySeconds: Double, task: Runnable): Cancellable {
        val entry = Entry(delaySeconds, task)
        timers += entry
        return Cancellable { entry.cancelled = true }
    }

    override fun execute(task: Runnable) {
        immediate += task
    }

    val activeTimers: List<Entry> get() = timers.filterNot { it.cancelled }

    /** Fires the newest live timer, like the clock reaching its deadline. */
    fun fireLastTimer() {
        val entry = activeTimers.last()
        timers.remove(entry)
        entry.task.run()
    }

    fun runImmediate() {
        val tasks = immediate.toList()
        immediate.clear()
        tasks.forEach { it.run() }
    }
}

class Harness(
    val configuration: TelemetryConfiguration = vectorConfiguration(),
    val storage: MemoryStorage = MemoryStorage(),
    val transport: FakeTransport = FakeTransport(),
    val scheduler: ManualScheduler = ManualScheduler(),
    limits: TelemetryLimits = TelemetryLimits(),
    start: Long = 1_797_163_200_000L,
) {
    var now = start
    var counter = 0
    val issues = mutableListOf<TelemetryIssue>()
    var jitterValue = 0.0

    val services = TelemetryServices(
        now = { now },
        makeId = { String.format("00000000-0000-4000-8000-%012d", ++counter) },
        jitter = { maximum -> jitterValue * maximum },
        report = { issues += it },
    )

    val client = TelemetryClient(
        configuration = configuration,
        app = "com.streamentry.linepay.android",
        metadata = TelemetryMetadata.sanitized("1.1.1", "14", "phone", "pt-BR"),
        storage = storage,
        transport = transport,
        scheduler = scheduler,
        services = services,
        limits = limits,
    )

    fun names(): List<String> = client.queuedEvents().map { it.name }
}
