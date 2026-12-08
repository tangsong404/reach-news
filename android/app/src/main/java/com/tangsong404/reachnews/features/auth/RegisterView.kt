package com.tangsong404.reachnews.features.auth

import android.annotation.SuppressLint
import android.webkit.JavascriptInterface
import android.webkit.WebView
import android.webkit.WebViewClient
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material.icons.outlined.CheckCircle
import androidx.compose.material.icons.outlined.ErrorOutline
import androidx.compose.material.icons.outlined.RadioButtonUnchecked
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.viewinterop.AndroidView
import com.tangsong404.reachnews.app.LocalAppLocale
import com.tangsong404.reachnews.design.EditorialBackTopBar
import com.tangsong404.reachnews.design.GlassPillButton
import com.tangsong404.reachnews.design.InlineNotice
import com.tangsong404.reachnews.design.InlineNoticeKind
import com.tangsong404.reachnews.design.NavTitle
import com.tangsong404.reachnews.design.Palette
import com.tangsong404.reachnews.design.Space
import com.tangsong404.reachnews.design.TypeFace
import com.tangsong404.reachnews.domain.EmailCodeFailure
import com.tangsong404.reachnews.domain.L10n
import com.tangsong404.reachnews.domain.RegistrationError
import com.tangsong404.reachnews.state.SessionStore
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun RegisterView(
    session: SessionStore,
    onBack: () -> Unit
) {
    val locale = LocalAppLocale.current
    val scope = rememberCoroutineScope()

    BackHandler { onBack() }

    var nickname by remember { mutableStateOf("") }
    var email by remember { mutableStateOf("") }
    var password by remember { mutableStateOf("") }
    var passwordConfirm by remember { mutableStateOf("") }
    var inviteCode by remember { mutableStateOf("") }
    var error by remember { mutableStateOf<RegistrationError?>(null) }

    var captchaEnabled by remember { mutableStateOf(false) }
    var captchaSiteKey by remember { mutableStateOf<String?>(null) }
    var captchaToken by remember { mutableStateOf<String?>(null) }
    var captchaFailed by remember { mutableStateOf(false) }
    var showsCaptchaSheet by remember { mutableStateOf(false) }

    var emailCode by remember { mutableStateOf("") }
    var emailVerificationAvailable by remember { mutableStateOf(true) }
    var codeFailure by remember { mutableStateOf<EmailCodeFailure?>(null) }
    var codeSent by remember { mutableStateOf(false) }
    var inviteRequired by remember { mutableStateOf(false) }
    var isSendingCode by remember { mutableStateOf(false) }
    var resendCountdown by remember { mutableIntStateOf(0) }

    LaunchedEffect(Unit) {
        val config = session.loadCaptchaConfig()
        captchaEnabled = config?.enabled ?: false
        captchaSiteKey = config?.siteKey
    }

    LaunchedEffect(resendCountdown) {
        if (resendCountdown > 0) {
            delay(1000L)
            resendCountdown -= 1
        }
    }

    val canSubmit = nickname.trim().isNotEmpty() &&
        email.trim().isNotEmpty() &&
        password.isNotEmpty() &&
        passwordConfirm.isNotEmpty() &&
        !session.isRegistering &&
        (!captchaEnabled || !captchaToken.isNullOrEmpty()) &&
        (!inviteRequired || inviteCode.trim().isNotEmpty())

    val canSendCode = !isSendingCode && resendCountdown == 0 && email.trim().isNotEmpty()

    fun submit() {
        if (!canSubmit) return
        error = null
        scope.launch {
            val failure = session.register(
                nickname = nickname,
                email = email,
                password = password,
                passwordConfirm = passwordConfirm,
                inviteCode = inviteCode.trim(),
                captchaToken = if (captchaEnabled) captchaToken else null,
                emailCode = if (emailVerificationAvailable && emailCode.isNotEmpty()) emailCode else null
            )
            if (failure != null) {
                error = failure
                if (failure.code == "invite_not_found" || failure.code == "invite_required") {
                    inviteRequired = true
                }
                if (failure.code == "captcha_failed" || failure.code == "captcha_required") {
                    captchaToken = null
                    captchaFailed = true
                }
            }
        }
    }

    Scaffold(
        containerColor = Palette.canvas,
        topBar = {
            EditorialBackTopBar(
                title = L10n.string("register.title", locale),
                onBack = onBack,
                trailing = {
                    GlassPillButton(
                        text = L10n.string("register.submit", locale),
                        enabled = canSubmit,
                        loading = session.isRegistering,
                        onClick = { submit() }
                    )
                }
            )
        }
    ) { innerPadding ->
        Column(
            modifier = Modifier
                .fillMaxSize()
                .padding(innerPadding)
                .imePadding()
                .verticalScroll(rememberScrollState())
                .padding(horizontal = Space.xl)
                .padding(top = Space.l, bottom = 44.dp),
            verticalArrangement = Arrangement.spacedBy(Space.l)
        ) {
            error?.let { err ->
                val msg = err.message.trim().ifEmpty { L10n.string(err.fallbackKey, locale) }
                InlineNotice(text = msg, kind = InlineNoticeKind.ERROR)
            }

            RegisterField(
                label = L10n.string("register.nickname", locale),
                value = nickname,
                onValueChange = { nickname = it }
            )

            RegisterField(
                label = L10n.string("register.email", locale),
                value = email,
                onValueChange = { email = it },
                keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Email)
            )

            RegisterField(
                label = L10n.string("register.password", locale),
                value = password,
                onValueChange = { password = it },
                isPassword = true
            )

            RegisterField(
                label = L10n.string("register.passwordConfirm", locale),
                value = passwordConfirm,
                onValueChange = { passwordConfirm = it },
                isPassword = true
            )

            RegisterField(
                label = L10n.string(if (inviteRequired) "register.inviteCode.required" else "register.inviteCode", locale),
                value = inviteCode,
                onValueChange = { inviteCode = it },
                keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Characters)
            )

            if (emailVerificationAvailable) {
                Column(verticalArrangement = Arrangement.spacedBy(Space.xs)) {
                    Text(
                        text = L10n.string("register.emailCode", locale),
                        style = TypeFace.label(11f).copy(letterSpacing = 1.sp),
                        color = Palette.inkTertiary
                    )
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(Space.s)
                    ) {
                        Box(
                            modifier = Modifier
                                .weight(1f)
                                .clip(RoundedCornerShape(10.dp))
                                .background(Palette.surface)
                                .border(1.dp, Palette.line, RoundedCornerShape(10.dp))
                                .padding(horizontal = 13.dp, vertical = 11.dp)
                        ) {
                            BasicTextField(
                                value = emailCode,
                                onValueChange = { emailCode = it },
                                singleLine = true,
                                textStyle = TypeFace.body(14f).copy(color = Palette.ink),
                                cursorBrush = SolidColor(Palette.ink),
                                keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
                                modifier = Modifier.fillMaxWidth()
                            )
                        }
                        TextButton(
                            enabled = canSendCode,
                            onClick = {
                                isSendingCode = true
                                codeFailure = null
                                codeSent = false
                                scope.launch {
                                    val failure = session.requestEmailCode(email, "register", captchaToken)
                                    isSendingCode = false
                                    if (failure != null) {
                                        codeFailure = failure
                                        if (failure.isMailNotConfigured) emailVerificationAvailable = false
                                        failure.retryAfterSeconds?.takeIf { it > 0 }?.let { resendCountdown = it }
                                    } else {
                                        codeSent = true
                                        resendCountdown = 60
                                    }
                                }
                            }
                        ) {
                            if (isSendingCode) {
                                CircularProgressIndicator(modifier = Modifier.size(16.dp), strokeWidth = 2.dp)
                            } else {
                                Text(
                                    text = if (resendCountdown > 0) {
                                        L10n.format("register.emailCode.resendIn", locale, resendCountdown)
                                    } else {
                                        L10n.string("register.emailCode.send", locale)
                                    },
                                    style = TypeFace.label(12.5f),
                                    color = if (canSendCode) Palette.ink else Palette.inkTertiary
                                )
                            }
                        }
                    }
                    if (codeSent && codeFailure == null) {
                        Text(
                            text = L10n.string("register.emailCode.sent", locale),
                            style = TypeFace.footnote,
                            color = Palette.runningForeground
                        )
                    }
                    codeFailure?.let { cf ->
                        val msg = cf.message.trim().ifEmpty { L10n.string("register.error.unknown", locale) }
                        Text(
                            text = msg,
                            style = TypeFace.footnote,
                            color = Palette.failedForeground
                        )
                    }
                }
            }

            if (captchaEnabled) {
                Column(verticalArrangement = Arrangement.spacedBy(Space.xs)) {
                    Text(
                        text = L10n.string("register.captcha", locale),
                        style = TypeFace.label(11f).copy(letterSpacing = 1.sp),
                        color = Palette.inkTertiary
                    )
                    val bg = when {
                        captchaToken != null -> Palette.runningBackground
                        captchaFailed -> Palette.failedBackground
                        else -> Palette.surface
                    }
                    val borderColor = when {
                        captchaToken != null -> Palette.runningForeground.copy(alpha = 0.35f)
                        captchaFailed -> Palette.failedForeground.copy(alpha = 0.35f)
                        else -> Palette.line
                    }
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(10.dp))
                            .background(bg)
                            .border(1.dp, borderColor, RoundedCornerShape(10.dp))
                            .clickable { showsCaptchaSheet = true }
                            .padding(horizontal = 14.dp, vertical = 12.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(Space.s)
                    ) {
                        Icon(
                            imageVector = when {
                                captchaToken != null -> Icons.Outlined.CheckCircle
                                captchaFailed -> Icons.Outlined.ErrorOutline
                                else -> Icons.Outlined.RadioButtonUnchecked
                            },
                            contentDescription = null,
                            tint = when {
                                captchaToken != null -> Palette.runningForeground
                                captchaFailed -> Palette.failedForeground
                                else -> Palette.inkTertiary
                            },
                            modifier = Modifier.size(18.dp)
                        )
                        Text(
                            text = L10n.string(
                                if (captchaToken != null) "register.captcha.done" else "register.captcha.open",
                                locale
                            ),
                            style = TypeFace.body(13.5f),
                            color = when {
                                captchaToken != null -> Palette.runningForeground
                                captchaFailed -> Palette.failedForeground
                                else -> Palette.ink
                            },
                            modifier = Modifier.weight(1f)
                        )
                        if (captchaToken != null) {
                            Text(
                                text = L10n.string("register.captcha.redo", locale),
                                style = TypeFace.label(11f),
                                color = Palette.inkTertiary,
                                modifier = Modifier.clickable {
                                    captchaToken = null
                                    captchaFailed = false
                                    showsCaptchaSheet = true
                                }
                            )
                        } else {
                            Icon(
                                imageVector = Icons.AutoMirrored.Filled.KeyboardArrowRight,
                                contentDescription = null,
                                tint = Palette.inkTertiary,
                                modifier = Modifier.size(16.dp)
                            )
                        }
                    }
                    if (captchaFailed) {
                        Text(
                            text = L10n.string("register.captcha.failed", locale),
                            style = TypeFace.footnote,
                            color = Palette.failedForeground
                        )
                    } else if (captchaToken == null) {
                        Text(
                            text = L10n.string("register.captcha.hint", locale),
                            style = TypeFace.footnote,
                            color = Palette.inkTertiary
                        )
                    }
                }
            }
        }
    }

    if (showsCaptchaSheet) {
        HCaptchaSheet(
            siteKey = captchaSiteKey,
            baseURL = session.resolvedBaseURL,
            onToken = { token ->
                captchaToken = token
                captchaFailed = false
                showsCaptchaSheet = false
            },
            onFailure = {
                captchaToken = null
                captchaFailed = true
            },
            onDismiss = { showsCaptchaSheet = false }
        )
    }
}

@Composable
private fun RegisterField(
    label: String,
    value: String,
    onValueChange: (String) -> Unit,
    isPassword: Boolean = false,
    keyboardOptions: KeyboardOptions = KeyboardOptions.Default
) {
    Column(verticalArrangement = Arrangement.spacedBy(Space.xs)) {
        Text(
            text = label,
            style = TypeFace.label(11f).copy(letterSpacing = 1.sp),
            color = Palette.inkTertiary
        )
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(10.dp))
                .background(Palette.surface)
                .border(1.dp, Palette.line, RoundedCornerShape(10.dp))
                .padding(horizontal = 13.dp, vertical = 11.dp)
        ) {
            BasicTextField(
                value = value,
                onValueChange = onValueChange,
                singleLine = true,
                textStyle = TypeFace.body(14f).copy(color = Palette.ink),
                cursorBrush = SolidColor(Palette.ink),
                visualTransformation = if (isPassword) PasswordVisualTransformation() else VisualTransformation.None,
                keyboardOptions = keyboardOptions,
                modifier = Modifier.fillMaxWidth()
            )
        }
    }
}

@SuppressLint("SetJavaScriptEnabled")
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun HCaptchaSheet(
    siteKey: String?,
    baseURL: String,
    onToken: (String) -> Unit,
    onFailure: () -> Unit,
    onDismiss: () -> Unit
) {
    val locale = LocalAppLocale.current
    val sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)

    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = sheetState,
        containerColor = Palette.canvas
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .padding(bottom = Space.xxl)
        ) {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = Space.xl, vertical = Space.xs),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Spacer(modifier = Modifier.width(48.dp))
                Box(modifier = Modifier.weight(1f), contentAlignment = Alignment.Center) {
                    NavTitle(text = L10n.string("register.captcha", locale))
                }
                TextButton(onClick = onDismiss) {
                    Text(L10n.string("common.cancel", locale), style = TypeFace.body(14f), color = Palette.inkSecondary)
                }
            }

            if (siteKey.isNullOrEmpty()) {
                LaunchedEffect(Unit) { onFailure() }
                Box(
                    modifier = Modifier
                        .fillMaxWidth()
                        .height(240.dp),
                    contentAlignment = Alignment.Center
                ) {
                    Text(
                        text = L10n.string("register.captcha.failed", locale),
                        style = TypeFace.body(13f),
                        color = Palette.failedForeground,
                        modifier = Modifier.padding(Space.xl)
                    )
                }
            } else {
                val html = remember(siteKey) {
                    """
                    <!doctype html>
                    <html>
                    <head>
                    <meta name="viewport" content="width=device-width, initial-scale=1, maximum-scale=1">
                    <script src="https://js.hcaptcha.com/1/api.js" async defer></script>
                    <style>
                      html,body{margin:0;padding:0;height:100%;background:transparent;}
                      .wrap{display:flex;justify-content:center;align-items:center;min-height:100%;padding:8px 0;}
                    </style>
                    </head>
                    <body>
                    <div class="wrap">
                      <div class="h-captcha"
                           data-sitekey="$siteKey"
                           data-callback="onSolved"
                           data-expired-callback="onExpired"
                           data-error-callback="onError"></div>
                    </div>
                    <script>
                      function onSolved(token) { CaptchaBridge.onToken(token); }
                      function onExpired() { CaptchaBridge.onFailure(); }
                      function onError() { CaptchaBridge.onFailure(); }
                    </script>
                    </body>
                    </html>
                    """.trimIndent()
                }

                AndroidView(
                    factory = { context ->
                        WebView(context).apply {
                            settings.javaScriptEnabled = true
                            settings.domStorageEnabled = true
                            setBackgroundColor(android.graphics.Color.TRANSPARENT)
                            addJavascriptInterface(
                                object {
                                    @JavascriptInterface
                                    fun onToken(token: String) {
                                        post { onToken(token) }
                                    }

                                    @JavascriptInterface
                                    fun onFailure() {
                                        post { onFailure() }
                                    }
                                },
                                "CaptchaBridge"
                            )
                            webViewClient = WebViewClient()
                            loadDataWithBaseURL(baseURL, html, "text/html", "UTF-8", null)
                        }
                    },
                    modifier = Modifier
                        .fillMaxWidth()
                        .height(420.dp)
                )
            }
        }
    }
}
