package io.github.cnhynerodiskard.privatium

import android.app.Activity
import android.app.PendingIntent
import android.content.Intent
import android.content.IntentSender
import com.google.android.gms.auth.api.identity.AuthorizationRequest
import com.google.android.gms.auth.api.identity.AuthorizationResult
import com.google.android.gms.auth.api.identity.ClearTokenRequest
import com.google.android.gms.auth.api.identity.Identity
import com.google.android.gms.common.api.ApiException
import com.google.android.gms.common.api.CommonStatusCodes
import com.google.android.gms.common.api.Scope
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Gets the tokens for the app's own hidden folder in someone's Google Drive.
 *
 * Google Play services asks which account to use, and remembers what was allowed there. It
 * knows the app by its package name and by the key that it was signed with, so there is no
 * secret in here.
 *
 * The Dart side is AndroidGoogleAccount in lib/sync/google_account.dart.
 */
class GoogleAccount(private val activity: Activity) : MethodChannel.MethodCallHandler {
    private val client by lazy { Identity.getAuthorizationClient(activity) }

    /** Waits for someone to answer. */
    private var asking: MethodChannel.Result? = null

    fun register(messenger: BinaryMessenger) =
        MethodChannel(messenger, "privatium/google_account").setMethodCallHandler(this)

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "token" -> token(mayAsk = call.arguments == true, result)
            "forget" -> {
                val token = call.arguments as String
                client.clearToken(ClearTokenRequest.builder().setToken(token).build())
                    .addOnCompleteListener { result.success(null) }
            }
            "cancel" -> {
                activity.finishActivity(REQUEST)
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    /** The answer is null if someone was asked and decided not to. */
    private fun token(mayAsk: Boolean, result: MethodChannel.Result) {
        val request = AuthorizationRequest.builder()
            .setRequestedScopes(listOf(Scope(SCOPE)))
            .build()
        client.authorize(request)
            .addOnSuccessListener { answer ->
                when {
                    !answer.hasResolution() -> reply(answer, result)
                    mayAsk -> ask(answer.pendingIntent!!, result)
                    else -> result.error("signed_out", null, null)
                }
            }
            .addOnFailureListener { fail(it, result) }
    }

    private fun ask(question: PendingIntent, result: MethodChannel.Result) {
        // Nobody waits for the last one any more.
        asking?.success(null)
        asking = result
        try {
            activity.startIntentSenderForResult(question.intentSender, REQUEST, null, 0, 0, 0)
        } catch (e: IntentSender.SendIntentException) {
            asking = null
            fail(e, result)
        }
    }

    fun onActivityResult(request: Int, data: Intent?) {
        if (request != REQUEST) return
        val result = asking ?: return
        asking = null
        if (data == null) return result.success(null)
        try {
            reply(client.getAuthorizationResultFromIntent(data), result)
        } catch (e: ApiException) {
            if (e.statusCode == CommonStatusCodes.CANCELED) result.success(null) else fail(e, result)
        }
    }

    private fun reply(answer: AuthorizationResult, result: MethodChannel.Result) {
        val token = answer.accessToken
        // They can sign in and still say no to this.
        if (token == null || SCOPE !in answer.grantedScopes) {
            return result.error("signed_out", null, null)
        }
        result.success(token)
    }

    private fun fail(error: Exception, result: MethodChannel.Result) {
        val code = (error as? ApiException)?.statusCode
        val problem = when (code) {
            CommonStatusCodes.NETWORK_ERROR, CommonStatusCodes.TIMEOUT -> "offline"
            CommonStatusCodes.SIGN_IN_REQUIRED,
            CommonStatusCodes.INVALID_ACCOUNT,
            CommonStatusCodes.RESOLUTION_REQUIRED -> "signed_out"
            else -> "refused"
        }
        // This is about how the app is registered with Google, or about Google Play services.
        val name = code?.let(CommonStatusCodes::getStatusCodeString)
        result.error(problem, listOfNotNull(name, error.message).joinToString(" "), null)
    }

    private companion object {
        const val SCOPE = "https://www.googleapis.com/auth/drive.appdata"
        const val REQUEST = 0x60a6
    }
}
