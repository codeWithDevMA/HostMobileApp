package com.example.test_flutter_project

import android.os.Build
import android.security.keystore.KeyInfo
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import android.util.Log
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.math.BigInteger
import java.security.AlgorithmParameters
import java.security.KeyFactory
import java.security.KeyPairGenerator
import java.security.KeyStore
import java.security.PrivateKey
import java.security.PublicKey
import java.security.interfaces.ECPublicKey
import java.security.spec.ECGenParameterSpec
import java.security.spec.ECParameterSpec
import java.security.spec.ECPoint
import java.security.spec.ECPublicKeySpec
import java.security.spec.X509EncodedKeySpec
import java.util.UUID
import javax.crypto.KeyAgreement

class MainActivity : FlutterActivity() {
    private val hardwareKeyChannelName = "flutter_hybrid_crypto/hardware_key_agreement"
    private val logTag = "FlutterHybridCrypto"
    private val keyStoreAliasPrefix = "flutter_hybrid_crypto_p256_"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, hardwareKeyChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "generateKeyPair" -> {
                        val algorithm = call.argument<String>("algorithm")?.trim().orEmpty()
                        val preferStrongBox = call.argument<Boolean>("preferStrongBox") ?: true
                        when (algorithm.lowercase()) {
                            "p256" -> {
                                try {
                                    result.success(
                                        generateHardwareP256KeyPair(
                                            preferStrongBox = preferStrongBox,
                                        ),
                                    )
                                } catch (e: Exception) {
                                    Log.w(logTag, "Hardware-backed P-256 key generation failed.", e)
                                    result.error(
                                        "HARDWARE_KEY_UNAVAILABLE",
                                        e.message ?: "Hardware-backed P-256 key generation failed.",
                                        null,
                                    )
                                }
                            }
                            "mlkem768" -> {
                                result.error(
                                    "HARDWARE_KEY_UNSUPPORTED",
                                    "Hardware-backed ML-KEM is not available on Android.",
                                    null,
                                )
                            }
                            else -> {
                                result.error(
                                    "HARDWARE_KEY_UNSUPPORTED",
                                    "Unsupported hardware algorithm: $algorithm",
                                    null,
                                )
                            }
                        }
                    }
                    "deriveSharedSecret" -> {
                        val algorithm = call.argument<String>("algorithm")?.trim().orEmpty()
                        val keyId = call.argument<String>("key_id")?.trim().orEmpty()
                        val alias = call.argument<String>("alias")?.trim().orEmpty()
                        val peerMaterial = call.argument<String>("peer_material_b64")
                            ?.trim()
                            .orEmpty()

                        if (algorithm.lowercase() != "p256") {
                            result.error(
                                "HARDWARE_KEY_UNSUPPORTED",
                                "Hardware-backed shared secret derivation is only available for P-256 on Android.",
                                null,
                            )
                            return@setMethodCallHandler
                        }

                        val resolvedAlias = keyId.ifEmpty { alias }
                        if (resolvedAlias.isEmpty() || peerMaterial.isEmpty()) {
                            result.error(
                                "INVALID_ARGUMENT",
                                "key_id (or alias) and peer_material_b64 are required.",
                                null,
                            )
                            return@setMethodCallHandler
                        }

                        try {
                            result.success(
                                deriveHardwareP256SharedSecret(
                                    alias = resolvedAlias,
                                    peerMaterialB64 = peerMaterial,
                                ),
                            )
                        } catch (e: Exception) {
                            Log.w(logTag, "Hardware-backed P-256 shared secret derivation failed.", e)
                            result.error(
                                "HARDWARE_KEY_FAILED",
                                e.message ?: "Hardware-backed P-256 shared secret derivation failed.",
                                null,
                            )
                        }
                    }
                    "deleteKeyPair" -> {
                        val keyId = call.argument<String>("key_id")?.trim().orEmpty()
                        val alias = call.argument<String>("alias")?.trim().orEmpty()
                        val resolvedAlias = keyId.ifEmpty { alias }
                        if (resolvedAlias.isEmpty()) {
                            result.success(null)
                            return@setMethodCallHandler
                        }

                        try {
                            deleteHardwareP256KeyPair(resolvedAlias)
                            result.success(null)
                        } catch (e: Exception) {
                            Log.w(logTag, "Hardware-backed P-256 key deletion failed.", e)
                            result.error(
                                "HARDWARE_KEY_FAILED",
                                e.message ?: "Hardware-backed P-256 key deletion failed.",
                                null,
                            )
                        }
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.example/cert_fingerprint")
            .setMethodCallHandler { call, result ->
                if (call.method == "getSigningCertSha256") {
                    try {
                        result.success(readSigningCertSha256())
                    } catch (e: Exception) {
                        result.error("CERT_ERROR", e.message ?: "Unable to read signing certificate.", null)
                    }
                } else {
                    result.notImplemented()
                }
            }
    }

    @Suppress("DEPRECATION")
    private fun readSigningCertSha256(): String {
        val pm = packageManager
        val signatures = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            val info = pm.getPackageInfo(packageName, android.content.pm.PackageManager.GET_SIGNING_CERTIFICATES)
            val signingInfo = info.signingInfo
            if (signingInfo?.hasMultipleSigners() == true) signingInfo.apkContentsSigners else signingInfo?.signingCertificateHistory
        } else {
            pm.getPackageInfo(packageName, android.content.pm.PackageManager.GET_SIGNATURES).signatures
        }

        val certBytes = signatures?.firstOrNull()?.toByteArray()
            ?: throw IllegalStateException("No APK signing certificate found.")
        val digest = java.security.MessageDigest.getInstance("SHA-256").digest(certBytes)
        return digest.joinToString(":") { "%02X".format(it) }
    }

    private fun generateHardwareP256KeyPair(
        preferStrongBox: Boolean,
    ): Map<String, Any> {
        val alias = "$keyStoreAliasPrefix${UUID.randomUUID()}"
        val keyStore = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }

        try {
            val generator = KeyPairGenerator.getInstance(
                KeyProperties.KEY_ALGORITHM_EC,
                "AndroidKeyStore",
            )

            fun buildSpec(useStrongBox: Boolean): KeyGenParameterSpec {
                val builder = KeyGenParameterSpec.Builder(
                    alias,
                    KeyProperties.PURPOSE_AGREE_KEY,
                )
                    .setAlgorithmParameterSpec(ECGenParameterSpec("secp256r1"))
                    .setUserAuthenticationRequired(false)

                if (useStrongBox && Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                    builder.setIsStrongBoxBacked(true)
                }

                return builder.build()
            }

            if (preferStrongBox && Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                try {
                    generator.initialize(buildSpec(true))
                    generator.generateKeyPair()
                } catch (_: Exception) {
                    generator.initialize(buildSpec(false))
                    generator.generateKeyPair()
                }
            } else {
                generator.initialize(buildSpec(false))
                generator.generateKeyPair()
            }

            val privateKey = keyStore.getKey(alias, null) as? PrivateKey
                ?: throw IllegalStateException("Hardware-backed P-256 private key missing.")
            if (!isHardwareBackedPrivateKey(privateKey)) {
                throw IllegalStateException("Generated P-256 key is not hardware-backed.")
            }

            val certificate = keyStore.getCertificate(alias)
                ?: throw IllegalStateException("Hardware-backed P-256 certificate missing.")
            val publicKey = certificate.publicKey as? ECPublicKey
                ?: throw IllegalStateException("Hardware-backed P-256 public key missing.")
            val securityInfo = resolveHardwareP256SecurityLevel(privateKey)

            Log.i(
                logTag,
                "Hardware-backed P-256 key generation succeeded using ${securityInfo.first}.",
            )

            return mapOf(
                "id" to alias,
                "key_id" to alias,
                "alias" to alias,
                "publicKeyB64" to encodeP256PublicKeyBase64(publicKey),
                "public_key" to encodeP256PublicKeyBase64(publicKey),
                "provider" to "android_keystore",
                "securityLevel" to securityInfo.first,
                "security_level" to securityInfo.first,
                "strongBoxBacked" to securityInfo.second,
                "strong_box_backed" to securityInfo.second,
            )
        } catch (e: Exception) {
            try {
                keyStore.deleteEntry(alias)
            } catch (_: Exception) {
                // Ignore cleanup failures for failed hardware aliases.
            }
            throw e
        }
    }

    private fun deriveHardwareP256SharedSecret(
        alias: String,
        peerMaterialB64: String,
    ): String {
        val keyStore = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        val privateKey = keyStore.getKey(alias, null) as? PrivateKey
            ?: throw IllegalStateException("Hardware-backed P-256 private key missing.")
        if (!isHardwareBackedPrivateKey(privateKey)) {
            throw IllegalStateException("Hardware-backed P-256 private key is unavailable.")
        }

        val peerPublicKey = decodeP256PublicKey(peerMaterialB64)
        val agreement = KeyAgreement.getInstance("ECDH")
        agreement.init(privateKey)
        agreement.doPhase(peerPublicKey, true)
        val sharedSecret = agreement.generateSecret()
        if (sharedSecret.isEmpty()) {
            throw IllegalStateException("Hardware-backed shared secret is empty.")
        }

        Log.i(logTag, "Hardware-backed P-256 shared secret derivation succeeded.")
        return Base64.encodeToString(sharedSecret, Base64.NO_WRAP)
    }

    private fun deleteHardwareP256KeyPair(alias: String) {
        val keyStore = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        keyStore.deleteEntry(alias)
    }

    private fun encodeP256PublicKeyBase64(publicKey: ECPublicKey): String {
        val x = toFixedLengthBytes(publicKey.w.affineX, 32)
        val y = toFixedLengthBytes(publicKey.w.affineY, 32)
        val raw = ByteArray(65)
        raw[0] = 0x04
        System.arraycopy(x, 0, raw, 1, 32)
        System.arraycopy(y, 0, raw, 33, 32)
        return Base64.encodeToString(raw, Base64.NO_WRAP)
    }

    private fun decodeP256PublicKey(publicKeyB64: String): PublicKey {
        val bytes = Base64.decode(publicKeyB64, Base64.NO_WRAP)
        if (bytes.size == 65 && bytes[0] == 0x04.toByte()) {
            val x = BigInteger(1, bytes.copyOfRange(1, 33))
            val y = BigInteger(1, bytes.copyOfRange(33, 65))
            val params = algorithmParameters()
            return KeyFactory.getInstance("EC").generatePublic(
                ECPublicKeySpec(ECPoint(x, y), params),
            )
        }

        return KeyFactory.getInstance("EC").generatePublic(X509EncodedKeySpec(bytes))
    }

    private fun algorithmParameters(): ECParameterSpec {
        val params = AlgorithmParameters.getInstance("EC")
        params.init(ECGenParameterSpec("secp256r1"))
        return params.getParameterSpec(ECParameterSpec::class.java)
    }

    private fun toFixedLengthBytes(value: BigInteger, length: Int): ByteArray {
        val raw = value.toByteArray()
        if (raw.size == length) {
            return raw
        }

        val output = ByteArray(length)
        val copyStart = if (raw.size > length) raw.size - length else 0
        val copyLength = minOf(raw.size, length)
        System.arraycopy(raw, copyStart, output, length - copyLength, copyLength)
        return output
    }

    private fun isHardwareBackedPrivateKey(privateKey: PrivateKey): Boolean {
        return try {
            val keyFactory = KeyFactory.getInstance(privateKey.algorithm, "AndroidKeyStore")
            val keyInfo = keyFactory.getKeySpec(privateKey, KeyInfo::class.java)
            val strongBoxBacked =
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                    try {
                        KeyInfo::class.java
                            .getMethod("isStrongBoxBacked")
                            .invoke(keyInfo) as? Boolean ?: false
                    } catch (_: Exception) {
                        false
                    }
                } else {
                    false
                }
            val securityLevel =
                try {
                    KeyInfo::class.java
                        .getMethod("getSecurityLevel")
                        .invoke(keyInfo) as? Int
                } catch (_: Exception) {
                    null
                }
            val trustedEnvironmentLevel =
                try {
                    KeyProperties::class.java
                        .getField("SECURITY_LEVEL_TRUSTED_ENVIRONMENT")
                        .getInt(null)
                } catch (_: Exception) {
                    2
                }
            val strongBoxLevel =
                try {
                    KeyProperties::class.java
                        .getField("SECURITY_LEVEL_STRONGBOX")
                        .getInt(null)
                } catch (_: Exception) {
                    3
                }
            val hardwareBackedBySecurityLevel =
                securityLevel == trustedEnvironmentLevel || securityLevel == strongBoxLevel
            val insideSecureHardware =
                try {
                    KeyInfo::class.java
                        .getMethod("isInsideSecureHardware")
                        .invoke(keyInfo) as? Boolean ?: false
                } catch (_: Exception) {
                    false
                }
            strongBoxBacked || hardwareBackedBySecurityLevel || insideSecureHardware
        } catch (_: Exception) {
            false
        }
    }

    private fun resolveHardwareP256SecurityLevel(
        privateKey: PrivateKey,
    ): Pair<String, Boolean> {
        val keyFactory = KeyFactory.getInstance(privateKey.algorithm, "AndroidKeyStore")
        val keyInfo = keyFactory.getKeySpec(privateKey, KeyInfo::class.java)
        val strongBoxBacked =
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                try {
                    KeyInfo::class.java
                        .getMethod("isStrongBoxBacked")
                        .invoke(keyInfo) as? Boolean ?: false
                } catch (_: Exception) {
                    false
                }
            } else {
                false
            }
        val insideSecureHardware = keyInfo.isInsideSecureHardware

        return when {
            strongBoxBacked -> "strongbox" to true
            insideSecureHardware -> "trusted_environment" to false
            else -> throw IllegalStateException(
                "Hardware-backed P-256 is unavailable on this device.",
            )
        }
    }

    override fun getFlutterShellArgs(): io.flutter.embedding.engine.FlutterShellArgs {
        intent?.removeExtra("start-paused")
        val originalArgs = super.getFlutterShellArgs()
        val cleanedList = mutableListOf<String>()
        for (arg in originalArgs.toArray()) {
            if (arg != "--start-paused") {
                cleanedList.add(arg)
            }
        }
        return io.flutter.embedding.engine.FlutterShellArgs(cleanedList.toTypedArray())
    }

    override fun onCreate(savedInstanceState: android.os.Bundle?) {
        if (savedInstanceState != null) {
            intent?.removeExtra("start-paused")
        }
        super.onCreate(savedInstanceState)
        val wasKilled = savedInstanceState != null
        val msg = "onCreate (savedInstanceState != null: $wasKilled - ${if (wasKilled) "OS RECREATED ACTIVITY AFTER PROCESS TERMINATION" else "FRESH LAUNCH"})"
        Log.i("OS_LIFECYCLE", msg)
        logToPersistentFile("OS_LIFECYCLE", msg)
    }

    override fun onResume() {
        super.onResume()
        logToPersistentFile("OS_LIFECYCLE", "onResume")
    }

    override fun onPause() {
        super.onPause()
        logToPersistentFile("OS_LIFECYCLE", "onPause")
    }

    override fun onStop() {
        super.onStop()
        logToPersistentFile("OS_LIFECYCLE", "onStop")
    }

    override fun onDestroy() {
        super.onDestroy()
        logToPersistentFile("OS_LIFECYCLE", "onDestroy (Activity destroyed by OS)")
    }

    override fun onTrimMemory(level: Int) {
        super.onTrimMemory(level)
        val levelName = when (level) {
            android.content.ComponentCallbacks2.TRIM_MEMORY_RUNNING_MODERATE -> "TRIM_MEMORY_RUNNING_MODERATE (5)"
            android.content.ComponentCallbacks2.TRIM_MEMORY_RUNNING_LOW -> "TRIM_MEMORY_RUNNING_LOW (10)"
            android.content.ComponentCallbacks2.TRIM_MEMORY_RUNNING_CRITICAL -> "TRIM_MEMORY_RUNNING_CRITICAL (15 - High risk of process termination!)"
            android.content.ComponentCallbacks2.TRIM_MEMORY_UI_HIDDEN -> "TRIM_MEMORY_UI_HIDDEN (20 - UI moved to background)"
            android.content.ComponentCallbacks2.TRIM_MEMORY_BACKGROUND -> "TRIM_MEMORY_BACKGROUND (40 - Process entered LRU list)"
            android.content.ComponentCallbacks2.TRIM_MEMORY_MODERATE -> "TRIM_MEMORY_MODERATE (60 - Deep in background LRU)"
            android.content.ComponentCallbacks2.TRIM_MEMORY_COMPLETE -> "TRIM_MEMORY_COMPLETE (80 - App next to be killed by LMK!)"
            else -> "UNKNOWN ($level)"
        }
        val rt = Runtime.getRuntime()
        val usedMb = (rt.totalMemory() - rt.freeMemory()) / (1024 * 1024)
        val maxMb = rt.maxMemory() / (1024 * 1024)
        val msg = "onTrimMemory: $levelName | JVM Heap: ${usedMb}MB used / ${maxMb}MB max"
        Log.w("OS_MEMORY", msg)
        logToPersistentFile("OS_MEMORY", msg)
    }

    override fun onLowMemory() {
        super.onLowMemory()
        val rt = Runtime.getRuntime()
        val usedMb = (rt.totalMemory() - rt.freeMemory()) / (1024 * 1024)
        val maxMb = rt.maxMemory() / (1024 * 1024)
        val msg = "onLowMemory: System RAM critically exhausted! | JVM Heap: ${usedMb}MB used / ${maxMb}MB max"
        Log.e("OS_MEMORY", msg)
        logToPersistentFile("OS_MEMORY", msg)
    }

    private fun logToPersistentFile(tag: String, message: String) {
        try {
            val fileDir = getExternalFilesDir(null) ?: filesDir
            val logFile = java.io.File(fileDir, "epass_debug_logs.txt")
            val isoTime = java.text.SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss.SSSSSS", java.util.Locale.US).format(java.util.Date())
            val line = "[$isoTime][$tag] $message\n"
            logFile.appendText(line)
        } catch (_: Exception) {}
    }
}
