package com.tangsong404.reachnews

import android.graphics.Color
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.SystemBarStyle
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.remember
import com.tangsong404.reachnews.app.AppEnvironment
import com.tangsong404.reachnews.app.LocalAppEnvironment
import com.tangsong404.reachnews.app.LocalAppLocale
import com.tangsong404.reachnews.app.RootTabView
import com.tangsong404.reachnews.design.AppearanceMode
import com.tangsong404.reachnews.design.Palette
import com.tangsong404.reachnews.design.TypeFace

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge(
            statusBarStyle = SystemBarStyle.light(Color.TRANSPARENT, Color.TRANSPARENT),
            navigationBarStyle = SystemBarStyle.light(Color.TRANSPARENT, Color.TRANSPARENT)
        )
        setContent {
            val environment = remember { AppEnvironment.live(applicationContext) }
            val locale = environment.currentLocale
            val systemDark = isSystemInDarkTheme()
            val isDark = when (environment.appearanceMode) {
                AppearanceMode.SYSTEM -> systemDark
                AppearanceMode.LIGHT -> false
                AppearanceMode.DARK -> true
            }
            Palette.applyTheme(isDark = isDark, style = environment.readerStyle, tint = environment.themeTint)
            TypeFace.globalScale = environment.textScale

            SideEffect {
                val barStyle = if (isDark) {
                    SystemBarStyle.dark(Color.TRANSPARENT)
                } else {
                    SystemBarStyle.light(Color.TRANSPARENT, Color.TRANSPARENT)
                }
                enableEdgeToEdge(statusBarStyle = barStyle, navigationBarStyle = barStyle)
            }

            MaterialTheme(
                colorScheme = if (isDark) {
                    darkColorScheme(
                        primary = Palette.accent,
                        onPrimary = Palette.canvas,
                        background = Palette.canvas,
                        onBackground = Palette.ink,
                        surface = Palette.surface,
                        onSurface = Palette.ink
                    )
                } else {
                    lightColorScheme(
                        primary = Palette.accent,
                        onPrimary = Palette.canvas,
                        background = Palette.canvas,
                        onBackground = Palette.ink,
                        surface = Palette.surface,
                        onSurface = Palette.ink
                    )
                }
            ) {
                CompositionLocalProvider(
                    LocalAppEnvironment provides environment,
                    LocalAppLocale provides locale
                ) {
                    RootTabView()
                }
            }
        }
    }
}
