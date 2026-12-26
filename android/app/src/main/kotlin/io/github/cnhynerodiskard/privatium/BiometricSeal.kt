package io.github.cnhynerodiskard.privatium

import android.app.Activity
import android.hardware.biometrics.BiometricManager
import android.hardware.biometrics.BiometricPrompt
import android.os.Build
import android.os.CancellationSignal
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyPermanentlyInvalidatedException
import android.security.keystore.KeyProperties
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.security.GeneralSecurityException
import java.security.KeyStore
import java.security.ProviderException
import java.security.UnrecoverableKeyException
import javax.crypto.BadPaddingException
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/**
 * Locks a small secret with an AES-GCM key that never leaves the Android Keystore.
 *
 * The Keystore itself refuses to use the key without a fingerprint or face for that one
 * use, so the check can't be skipped by changing the app. The phone's PIN isn't accepted,
 * and adding a fingerprint or face destroys the key.
 *
 * The Dart side is DeviceBiometricSeal in lib/vault/biometric_seal.dart.
 */
class BiometricSeal(private val activity: Activity) : MethodChannel.MethodCallHandler {
    private val keyStore = KeyStore.getInstance(KEYSTORE).apply { load(null) }

    fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, "privatium/biometric_seal").setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        val reply = SingleReply(result, call.arguments as? ByteArray)
        try {
            when (call.method) {
                "seal" -> seal(call.arguments as ByteArray, reply)
                "open" -> open(call.arguments as ByteArray, reply)
                "forget" -> {
                    keyStore.deleteEntry(KEY_NAME)
                    reply.success(null)
                }
                else -> result.notImplemented()
            }
        } catch (_: KeyPermanentlyInvalidatedException) {
            reply.error("invalidated")
        } catch (e: UnrecoverableKeyException) {
            // Without a cause, the key is gone. With one, the Keystore failed to look.
            reply.error(if (e.cause == null) "invalidated" else "unavailable")
        } catch (_: GeneralSecurityException) {
            reply.error("unavailable")
        } catch (_: ProviderException) {
            reply.error("unavailable")
        }
    }

    /** Returns the nonce followed by the encrypted secret. */
    private fun seal(secret: ByteArray, reply: SingleReply) {
        val cipher = Cipher.getInstance(CIPHER)
        cipher.init(Cipher.ENCRYPT_MODE, newKey())
        authenticate(cipher, "Turn on biometric unlock", "Cancel", reply) {
            it.iv + it.doFinal(secret)
        }
    }

    private fun open(sealed: ByteArray, reply: SingleReply) {
        val key = keyStore.getKey(KEY_NAME, null) as? SecretKey
        if (key == null || sealed.size <= NONCE_BYTES) {
            reply.error("invalidated")
            return
        }
        val cipher = Cipher.getInstance(CIPHER)
        cipher.init(Cipher.DECRYPT_MODE, key, GCMParameterSpec(TAG_BITS, sealed, 0, NONCE_BYTES))
        authenticate(cipher, "Open your journal", "Use password", reply) {
            it.doFinal(sealed, NONCE_BYTES, sealed.size - NONCE_BYTES)
        }
    }

    /** Asks for a fingerprint or face, which lets [cipher] be [use]d once. */
    private fun authenticate(
        cipher: Cipher,
        title: String,
        cancel: String,
        reply: SingleReply,
        use: (Cipher) -> ByteArray,
    ) {
        val prompt = BiometricPrompt.Builder(activity)
            .setTitle(title)
            // The system reports this button here and nowhere else.
            .setNegativeButton(cancel, activity.mainExecutor) { _, _ -> reply.error("cancelled") }
            .apply {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                    setAllowedAuthenticators(BiometricManager.Authenticators.BIOMETRIC_STRONG)
                }
            }
            .build()
        prompt.authenticate(
            BiometricPrompt.CryptoObject(cipher),
            CancellationSignal(),
            activity.mainExecutor,
            object : BiometricPrompt.AuthenticationCallback() {
                override fun onAuthenticationSucceeded(result: BiometricPrompt.AuthenticationResult) {
                    try {
                        reply.success(use(cipher))
                    } catch (_: BadPaddingException) {
                        // The sealed bytes are damaged, or belong to another key.
                        reply.error("invalidated")
                    } catch (_: GeneralSecurityException) {
                        reply.error("unavailable")
                    } catch (_: ProviderException) {
                        reply.error("unavailable")
                    }
                }

                override fun onAuthenticationError(code: Int, message: CharSequence?) {
                    reply.error(
                        when (code) {
                            BiometricPrompt.BIOMETRIC_ERROR_USER_CANCELED,
                            BiometricPrompt.BIOMETRIC_ERROR_CANCELED,
                            BiometricPrompt.BIOMETRIC_ERROR_TIMEOUT -> "cancelled"
                            BiometricPrompt.BIOMETRIC_ERROR_LOCKOUT,
                            BiometricPrompt.BIOMETRIC_ERROR_LOCKOUT_PERMANENT -> "locked_out"
                            else -> "unavailable"
                        },
                    )
                }
            },
        )
    }

    /** Makes a key in place of the last one. */
    private fun newKey(): SecretKey {
        val purposes = KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT
        val spec = KeyGenParameterSpec.Builder(KEY_NAME, purposes)
            .setKeySize(256)
            .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
            .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
            .setUserAuthenticationRequired(true)
            .setInvalidatedByBiometricEnrollment(true)
            .apply {
                // Before Android 11, asking every time and refusing the PIN is what
                // setUserAuthenticationRequired does by itself.
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                    setUserAuthenticationParameters(0, KeyProperties.AUTH_BIOMETRIC_STRONG)
                }
            }
            .build()
        return KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, KEYSTORE)
            .apply { init(spec) }
            .generateKey()
    }

    /**
     * Passes on the first answer only, since Flutter crashes the app on a second one. Then
     * wipes the bytes that came in and went out, as either can be the secret.
     */
    private class SingleReply(
        private var result: MethodChannel.Result?,
        private val received: ByteArray?,
    ) {
        fun success(bytes: ByteArray?) = answer {
            it.success(bytes)
            bytes?.fill(0)
        }

        fun error(code: String) = answer { it.error(code, null, null) }

        private fun answer(send: (MethodChannel.Result) -> Unit) {
            val waiting = result ?: return
            result = null
            send(waiting)
            received?.fill(0)
        }
    }

    private companion object {
        const val KEYSTORE = "AndroidKeyStore"
        const val KEY_NAME = "privatium-biometric-v1"
        const val CIPHER = "AES/GCM/NoPadding"
        const val NONCE_BYTES = 12
        const val TAG_BITS = 128
    }
}
