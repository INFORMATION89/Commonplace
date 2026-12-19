package org.commonplace.android.ui

import android.os.Build
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.MaterialExpressiveTheme
import androidx.compose.material3.Typography
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.dynamicDarkColorScheme
import androidx.compose.material3.dynamicLightColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontVariation
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import org.commonplace.android.R

/** The only spacing values the screens use (Material's 4 dp grid). */
object Spacing {
    val small = 8.dp
    val medium = 16.dp
}

// Use each Material role's own weight and optical size. Compose resolves the sp axis
// against the current font scale, including when the user changes it at runtime.
private fun TextStyle.flex(): TextStyle {
    val weight = fontWeight ?: FontWeight.Normal
    return copy(
        fontFamily = FontFamily(
            Font(
                R.font.roboto_flex,
                weight = weight,
                variationSettings = FontVariation.Settings(
                    FontVariation.weight(weight.weight),
                    FontVariation.opticalSizing(fontSize),
                ),
            ),
        ),
    )
}

private val appType = Typography().run {
    copy(
        titleLarge = titleLarge.flex(),
        titleMedium = titleMedium.flex(),
        titleSmall = titleSmall.flex(),
        titleMediumEmphasized = titleMediumEmphasized.flex(),
        bodyLarge = bodyLarge.flex(),
        bodyMedium = bodyMedium.flex(),
        bodySmall = bodySmall.flex(),
        labelLarge = labelLarge.flex(),
        labelMedium = labelMedium.flex(),
        labelSmall = labelSmall.flex(),
    )
}

internal const val HEADER_TINT_ALPHA = 0.78f

@Composable
fun CommonplaceTheme(content: @Composable () -> Unit) {
    val dark = isSystemInDarkTheme()
    val colors = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
        val context = LocalContext.current
        if (dark) dynamicDarkColorScheme(context) else dynamicLightColorScheme(context)
    } else {
        if (dark) darkColorScheme() else lightColorScheme()
    }
    MaterialExpressiveTheme(colorScheme = colors, typography = appType, content = content)
}
