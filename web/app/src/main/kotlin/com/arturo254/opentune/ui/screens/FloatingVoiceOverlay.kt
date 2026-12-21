/*
 * OpenTune Project Original (2026)
 * Arturo254 (github.com/Arturo254)
 * Licensed Under GPL-3.0 | see git history for contributors
 */

package com.arturo254.opentune.ui.screens

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.scale
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.zIndex
import android.Manifest
import android.content.pm.PackageManager
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.navigation.compose.currentBackStackEntryAsState
import androidx.compose.ui.platform.LocalContext
import androidx.core.content.ContextCompat
import com.arturo254.opentune.ai.OpenTuneAiService
import com.arturo254.opentune.LocalDatabase
import com.arturo254.opentune.LocalPlayerConnection
import com.arturo254.opentune.R
import com.arturo254.opentune.ai.GlobalWakeWordController

@Composable
fun FloatingVoiceOverlay(navController: androidx.navigation.NavController? = null) {
    val context = LocalContext.current
    val visible by GlobalWakeWordController.isOverlayVisible.collectAsState()
    val transcript by GlobalWakeWordController.liveTranscript.collectAsState()
    val phase by GlobalWakeWordController.overlayPhase.collectAsState()
    val rms by GlobalWakeWordController.rmsLevel.collectAsState()
    val activeMic by com.arturo254.opentune.ai.MicDeviceManager.activeMicLabel.collectAsState()
    val playerConnection = LocalPlayerConnection.current
    val database = LocalDatabase.current
    GlobalWakeWordController.bindConnection { playerConnection }
    GlobalWakeWordController.bindDatabase { database }

    // Auto-start wake word on app launch when enabled (default: true)
    LaunchedEffect(Unit) {
        val cfg = OpenTuneAiService.loadConfig(context)
        val granted = ContextCompat.checkSelfPermission(context, Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED
        if (cfg.wakeWordEnabled && granted && !GlobalWakeWordController.isEnabled.value) {
            GlobalWakeWordController.start(
                appContext = context.applicationContext,
                playerProvider = { playerConnection?.player },
                navControllerProvider = { navController },
            )
        }
    }

    val infinite = rememberInfiniteTransition(label = "voice_pulse")
    val pulse by infinite.animateFloat(
        initialValue = 0.92f,
        targetValue = 1.18f,
        animationSpec = infiniteRepeatable(
            animation = tween(850, easing = FastOutSlowInEasing),
            repeatMode = RepeatMode.Reverse,
        ),
        label = "pulse_scale",
    )

    val glowBrush = Brush.linearGradient(
        colors = listOf(
            Color(0xFF4285F4),
            Color(0xFF9B72CB),
            Color(0xFFD96570),
            MaterialTheme.colorScheme.primary,
        ),
    )

    // Compact floating sparkle button for 1-tap OpenTune AI access when overlay is hidden
    val backStackEntry = navController?.let { it.currentBackStackEntryAsState().value }
    val currentRoute = backStackEntry?.destination?.route
    val showFab = !visible && currentRoute != "ai_assistant" && currentRoute != "music_video"
    val hasMiniPlayer = playerConnection?.player?.currentMediaItem != null
    val fabBottomPadding = if (hasMiniPlayer) 182.dp else 104.dp
    AnimatedVisibility(
        visible = showFab,
        enter = fadeIn(),
        exit = fadeOut(),
    ) {
        Box(
            modifier = Modifier
                .fillMaxSize()
                .zIndex(98f)
                .navigationBarsPadding()
                .padding(end = 18.dp, bottom = fabBottomPadding),
            contentAlignment = Alignment.BottomEnd,
        ) {
            Surface(
                modifier = Modifier
                    .size(46.dp)
                    .clickable { navController?.navigate("ai_assistant") },
                shape = CircleShape,
                color = MaterialTheme.colorScheme.surfaceContainerHigh.copy(alpha = 0.92f),
                shadowElevation = 8.dp,
            ) {
                Box(contentAlignment = Alignment.Center) {
                    Icon(
                        painter = painterResource(R.drawable.auto_awesome),
                        contentDescription = "OpenTune AI",
                        tint = MaterialTheme.colorScheme.primary,
                        modifier = Modifier.size(22.dp),
                    )
                }
            }
        }
    }

    AnimatedVisibility(
        visible = visible,
        enter = slideInVertically(initialOffsetY = { it / 2 }) + fadeIn(),
        exit = slideOutVertically(targetOffsetY = { it / 2 }) + fadeOut(),
    ) {
        Box(
            modifier = Modifier
                .fillMaxSize()
                .zIndex(99f)
                .navigationBarsPadding()
                .padding(start = 16.dp, end = 16.dp, bottom = 108.dp),
            contentAlignment = Alignment.BottomCenter,
        ) {
            Surface(
                modifier = Modifier
                    .fillMaxWidth()
                    .border(width = 1.6.dp, brush = glowBrush, shape = RoundedCornerShape(28.dp))
                    .clickable { GlobalWakeWordController.dismissOverlay(playerConnection?.player) },
                shape = RoundedCornerShape(28.dp),
                color = MaterialTheme.colorScheme.surfaceContainerHigh.copy(alpha = 0.96f),
                shadowElevation = 14.dp,
            ) {
                Row(
                    modifier = Modifier.padding(horizontal = 16.dp, vertical = 14.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(14.dp),
                ) {
                    Box(contentAlignment = Alignment.Center, modifier = Modifier.size(48.dp)) {
                        Box(
                            modifier = Modifier
                                .size(46.dp)
                                .scale(if (phase == "listening") pulse + (rms * 0.25f) else 1f)
                                .clip(CircleShape)
                                .background(glowBrush.copyAlphaFallback()),
                        )
                        Box(
                            modifier = Modifier
                                .size(38.dp)
                                .clip(CircleShape)
                                .background(glowBrush),
                            contentAlignment = Alignment.Center,
                        ) {
                            Icon(
                                painter = painterResource(R.drawable.mic),
                                contentDescription = "OpenTune AI Voice",
                                tint = Color.White,
                                modifier = Modifier.size(20.dp),
                            )
                        }
                    }

                    Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                        Text(
                            text = when (phase) {
                                "thinking" -> "OpenTune AI • Thinking..."
                                "reply" -> "OpenTune AI"
                                else -> "OpenTune AI • Listening..."
                            },
                            style = MaterialTheme.typography.labelMedium,
                            fontWeight = FontWeight.Bold,
                            color = MaterialTheme.colorScheme.primary,
                        )
                        Text(
                            text = transcript.ifBlank { "I'm listening..." },
                            style = MaterialTheme.typography.bodyMedium,
                            color = MaterialTheme.colorScheme.onSurface,
                        )
                        Text(
                            text = "Mic: $activeMic",
                            style = MaterialTheme.typography.labelSmall,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                    }
                }
            }
        }
    }
}

private fun Brush.copyAlphaFallback(): Brush = this
