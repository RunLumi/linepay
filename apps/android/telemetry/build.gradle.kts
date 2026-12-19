// First-party anonymous usage statistics (ADR 0037). Pure JVM so the protocol is unit-testable.
// Pay logic must never depend on this module: :domain and :backup stay free of it, and only :app
// links it. scripts/tests/test_telemetry_boundary_android.py enforces that.
plugins { kotlin("jvm") }
kotlin {
    jvmToolchain(21)
    compilerOptions { allWarningsAsErrors.set(true); jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17) }
}
java { sourceCompatibility = JavaVersion.VERSION_17; targetCompatibility = JavaVersion.VERSION_17 }
dependencyLocking { lockAllConfigurations() }
dependencies {
    // Gson is already a verified dependency of :app. It is used only through JsonObject/JsonParser,
    // so release shrinking cannot rename anything that is persisted.
    implementation("com.google.code.gson:gson:2.11.0")
    testImplementation("junit:junit:4.13.2")
}
tasks.test { useJUnit() }
