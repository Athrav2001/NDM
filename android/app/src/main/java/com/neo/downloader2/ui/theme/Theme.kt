package com.neo.downloader2.ui.theme

import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color

private val NeoDarkColors = darkColorScheme(
    primary = Color(0xFF4F8CFF),
    onPrimary = Color.White,
    secondary = Color(0xFF00D2A0),
    background = Color(0xFF0B0F17),
    surface = Color(0xFF121824),
    surfaceVariant = Color(0xFF1B2434),
    onBackground = Color(0xFFE9EEF7),
    onSurface = Color(0xFFE9EEF7)
)

@Composable
fun NeoTheme(content: @Composable () -> Unit) {
    MaterialTheme(
        colorScheme = NeoDarkColors,
        content = content
    )
}
