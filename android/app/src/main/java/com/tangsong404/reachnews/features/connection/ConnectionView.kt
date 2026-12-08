package com.tangsong404.reachnews.features.connection

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusDirection
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.tangsong404.reachnews.R
import com.tangsong404.reachnews.app.LocalAppLocale
import com.tangsong404.reachnews.design.BrandMark
import com.tangsong404.reachnews.design.InlineNotice
import com.tangsong404.reachnews.design.InlineNoticeKind
import com.tangsong404.reachnews.design.Palette
import com.tangsong404.reachnews.design.PrimaryButton
import com.tangsong404.reachnews.design.Space
import com.tangsong404.reachnews.design.TypeFace
import com.tangsong404.reachnews.domain.L10n
import com.tangsong404.reachnews.features.auth.RegisterView
import com.tangsong404.reachnews.state.SessionStore
import kotlinx.coroutines.launch

@Composable
fun ConnectionView(
    session: SessionStore,
    isReplacingCredential: Boolean = false,
    onDismiss: () -> Unit = {}
) {
    val locale = LocalAppLocale.current
    val scope = rememberCoroutineScope()
    val focusManager = LocalFocusManager.current
    var showsRegister by remember { mutableStateOf(false) }

    LaunchedEffect(Unit) {
        session.password = ""
    }

    if (showsRegister) {
        RegisterView(
            session = session,
            onBack = { showsRegister = false }
        )
        return
    }

    fun submit() {
        if (!session.canSubmit) return
        focusManager.clearFocus()
        scope.launch {
            val ok = session.signIn()
            if (ok && isReplacingCredential) {
                onDismiss()
            }
        }
    }

    Scaffold(
        containerColor = Palette.canvas,
        topBar = {
            if (isReplacingCredential) {
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(horizontal = Space.s, vertical = Space.xs),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    TextButton(onClick = onDismiss) {
                        Text(
                            text = L10n.string("common.cancel", locale),
                            style = TypeFace.body(14f),
                            color = Palette.inkSecondary
                        )
                    }
                }
            }
        }
    ) { innerPadding ->
        Box(
            modifier = Modifier
                .fillMaxSize()
                .padding(innerPadding)
                .imePadding(),
            contentAlignment = Alignment.Center
        ) {
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .verticalScroll(rememberScrollState())
                    .padding(horizontal = Space.xl, vertical = Space.xl),
                verticalArrangement = Arrangement.spacedBy(Space.xl)
            ) {
                // BrandMark + Reach News (no URL input, no explanatory subtitle)
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(bottom = 12.dp),
                    horizontalArrangement = Arrangement.spacedBy(12.dp, Alignment.CenterHorizontally),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    BrandMark(drawableRes = R.drawable.logo_mark_ink, size = 52.dp)
                    Text(
                        text = "Reach News",
                        style = TypeFace.title(30f),
                        color = Palette.ink
                    )
                }

                // Error banner
                val currentState = session.state
                if (currentState is SessionStore.State.Failed) {
                    val error = currentState.error
                    val detail = when {
                        error.isOffline -> L10n.string("error.offline.detail", locale)
                        error.isTooManyAttempts -> L10n.string("login.throttled.detail", locale)
                        else -> error.detailText
                    }
                    InlineNotice(
                        text = L10n.string(error.messageKey, locale),
                        detail = detail,
                        kind = InlineNoticeKind.ERROR
                    )
                }

                // Throttle banner
                if (session.isThrottled) {
                    InlineNotice(
                        text = L10n.string("login.throttled.title", locale),
                        detail = L10n.format("login.throttled.wait", locale, session.throttleRemainingSeconds),
                        kind = InlineNoticeKind.WARNING
                    )
                }

                // Username or email
                ConnectionField(label = L10n.string("login.username.heading", locale)) {
                    StyledBasicTextField(
                        value = session.username,
                        onValueChange = { session.username = it },
                        placeholder = L10n.string("login.username.placeholder", locale),
                        keyboardOptions = KeyboardOptions(
                            keyboardType = KeyboardType.Text,
                            imeAction = ImeAction.Next
                        ),
                        keyboardActions = KeyboardActions(
                            onNext = { focusManager.moveFocus(FocusDirection.Down) }
                        )
                    )
                }

                // Password
                ConnectionField(label = L10n.string("login.password.heading", locale)) {
                    StyledBasicTextField(
                        value = session.password,
                        onValueChange = { session.password = it },
                        placeholder = L10n.string("login.password.placeholder", locale),
                        isPassword = true,
                        keyboardOptions = KeyboardOptions(
                            keyboardType = KeyboardType.Password,
                            imeAction = ImeAction.Go
                        ),
                        keyboardActions = KeyboardActions(
                            onGo = { submit() }
                        )
                    )
                }

                PrimaryButton(
                    title = L10n.string(
                        if (session.isSigningIn) "login.signingIn" else "login.submit",
                        locale
                    ),
                    enabled = session.canSubmit,
                    onClick = { submit() }
                )

                if (!isReplacingCredential) {
                    Box(
                        modifier = Modifier.fillMaxWidth(),
                        contentAlignment = Alignment.Center
                    ) {
                        Text(
                            text = L10n.string("login.goRegister", locale),
                            style = TypeFace.body(13f).copy(textDecoration = TextDecoration.Underline),
                            color = Palette.inkSecondary,
                            modifier = Modifier
                                .clickable { showsRegister = true }
                                .padding(vertical = Space.xxs)
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun ConnectionField(
    label: String,
    content: @Composable () -> Unit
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
            content()
        }
    }
}

@Composable
private fun StyledBasicTextField(
    value: String,
    onValueChange: (String) -> Unit,
    placeholder: String,
    isPassword: Boolean = false,
    keyboardOptions: KeyboardOptions = KeyboardOptions.Default,
    keyboardActions: KeyboardActions = KeyboardActions.Default
) {
    BasicTextField(
        value = value,
        onValueChange = onValueChange,
        singleLine = true,
        textStyle = TypeFace.body(14f).copy(color = Palette.ink),
        cursorBrush = SolidColor(Palette.ink),
        visualTransformation = if (isPassword) PasswordVisualTransformation() else VisualTransformation.None,
        keyboardOptions = keyboardOptions,
        keyboardActions = keyboardActions,
        modifier = Modifier.fillMaxWidth(),
        decorationBox = { innerTextField ->
            Box(contentAlignment = Alignment.CenterStart) {
                if (value.isEmpty()) {
                    Text(
                        text = placeholder,
                        style = TypeFace.body(14f),
                        color = Palette.inkTertiary
                    )
                }
                innerTextField()
            }
        }
    )
}
