package com.arturo254.opentune.ui.component

import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.size
import androidx.compose.material3.LocalContentColor
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp

@Composable
fun AnimatedAiBotIcon(
    modifier: Modifier = Modifier,
    size: Dp = 18.dp,
    tint: Color = LocalContentColor.current,
) {
    val transition = rememberInfiniteTransition(label = "aiBot")
    val bobY by transition.animateFloat(
        initialValue = 0f,
        targetValue = -1.6f,
        animationSpec = infiniteRepeatable(
            animation = tween(1200, easing = FastOutSlowInEasing),
            repeatMode = RepeatMode.Reverse,
        ),
        label = "bobY",
    )
    val waveDeg by transition.animateFloat(
        initialValue = -24f,
        targetValue = 16f,
        animationSpec = infiniteRepeatable(
            animation = tween(800, easing = FastOutSlowInEasing),
            repeatMode = RepeatMode.Reverse,
        ),
        label = "waveDeg",
    )

    Canvas(modifier = modifier.size(size)) {
        val s = this.size.minDimension / 24f
        val stroke = Stroke(width = 1.8f * s, cap = StrokeCap.Round)
        translate(top = bobY * s) {
            // Antenna
            drawLine(tint, Offset(12f * s, 2.5f * s), Offset(12f * s, 5.5f * s), strokeWidth = 1.8f * s, cap = StrokeCap.Round)
            drawCircle(tint, radius = 1.1f * s, center = Offset(12f * s, 2f * s))
            // Head
            drawRoundRect(
                color = tint.copy(alpha = 0.16f),
                topLeft = Offset(5.5f * s, 5.5f * s),
                size = Size(13f * s, 9f * s),
                cornerRadius = CornerRadius(3.5f * s, 3.5f * s),
            )
            drawRoundRect(
                color = tint,
                topLeft = Offset(5.5f * s, 5.5f * s),
                size = Size(13f * s, 9f * s),
                cornerRadius = CornerRadius(3.5f * s, 3.5f * s),
                style = stroke,
            )
            // Eyes + smile
            drawCircle(tint, radius = 1.15f * s, center = Offset(9.5f * s, 10f * s))
            drawCircle(tint, radius = 1.15f * s, center = Offset(14.5f * s, 10f * s))
            val smile = Path().apply {
                moveTo(9.5f * s, 12.6f * s)
                quadraticTo(12f * s, 13.6f * s, 14.5f * s, 12.6f * s)
            }
            drawPath(smile, tint, style = stroke)
            // Torso
            drawRoundRect(
                color = tint.copy(alpha = 0.16f),
                topLeft = Offset(7.5f * s, 15.5f * s),
                size = Size(9f * s, 5.5f * s),
                cornerRadius = CornerRadius(2.2f * s, 2.2f * s),
            )
            drawRoundRect(
                color = tint,
                topLeft = Offset(7.5f * s, 15.5f * s),
                size = Size(9f * s, 5.5f * s),
                cornerRadius = CornerRadius(2.2f * s, 2.2f * s),
                style = stroke,
            )
            // Left arm
            drawLine(tint, Offset(7.5f * s, 17.2f * s), Offset(4.7f * s, 15.7f * s), strokeWidth = 1.8f * s, cap = StrokeCap.Round)
            // Waving puppet right arm
            rotate(degrees = waveDeg, pivot = Offset(16.5f * s, 17f * s)) {
                drawLine(tint, Offset(16.5f * s, 17f * s), Offset(19.7f * s, 14.4f * s), strokeWidth = 1.8f * s, cap = StrokeCap.Round)
                drawCircle(tint, radius = 1.05f * s, center = Offset(20.2f * s, 14f * s))
            }
        }
    }
}
