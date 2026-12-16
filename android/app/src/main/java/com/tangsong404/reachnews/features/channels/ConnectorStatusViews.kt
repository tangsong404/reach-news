package com.tangsong404.reachnews.features.channels

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.style.TextOverflow
import com.tangsong404.reachnews.app.LocalAppLocale
import com.tangsong404.reachnews.design.Palette
import com.tangsong404.reachnews.design.Space
import com.tangsong404.reachnews.design.TypeFace
import com.tangsong404.reachnews.domain.Connector
import com.tangsong404.reachnews.domain.L10n

@Composable
fun UnconfiguredConnectorRows(
    connectors: List<Connector>,
    onOpenConnector: (String) -> Unit,
    modifier: Modifier = Modifier
) {
    if (connectors.isEmpty()) return
    val locale = LocalAppLocale.current
    Column(
        modifier = modifier,
        verticalArrangement = Arrangement.spacedBy(Space.xs)
    ) {
        connectors.forEach { connector ->
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .testTag("channel_connector_unconnected_${connector.id}"),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(Space.s)
            ) {
                Text(
                    text = "${connector.name} · ${L10n.string("connector.notConnected", locale)}",
                    style = TypeFace.label(12f),
                    color = Palette.failedForeground,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.weight(1f)
                )
                TextButton(
                    onClick = { onOpenConnector(connector.id) },
                    modifier = Modifier.testTag("channel_connector_connect_${connector.id}")
                ) {
                    Text(
                        text = L10n.string("channel.connector.goConnect", locale),
                        style = TypeFace.label(12f),
                        color = Palette.accent
                    )
                }
            }
        }
    }
}

/// 频道操作遇到未连接凭据时的原生确认对话框：去连接 / 继续 / 取消。
@Composable
fun UnconfiguredConnectorAlertDialog(
    connectors: List<Connector>,
    onGoConnect: () -> Unit,
    onContinue: () -> Unit,
    onCancel: () -> Unit
) {
    if (connectors.isEmpty()) return
    val locale = LocalAppLocale.current
    val separator = if (locale.language.equals("zh", ignoreCase = true)) "、" else ", "
    val names = connectors.joinToString(separator) { it.name }
    AlertDialog(
        onDismissRequest = onCancel,
        containerColor = Palette.canvas,
        title = {
            Text(
                text = L10n.string("channel.connectors.confirm.title", locale),
                style = TypeFace.heading(16f),
                color = Palette.ink
            )
        },
        text = {
            Text(
                text = L10n.format("channel.connectors.confirm.message", locale, names),
                style = TypeFace.body(13.5f),
                color = Palette.inkSecondary
            )
        },
        confirmButton = {
            Row(
                horizontalArrangement = Arrangement.spacedBy(Space.xs),
                verticalAlignment = Alignment.CenterVertically
            ) {
                TextButton(
                    onClick = onCancel,
                    modifier = Modifier.testTag("channel_connector_dialog_cancel")
                ) {
                    Text(
                        text = L10n.string("common.cancel", locale),
                        style = TypeFace.body(14f),
                        color = Palette.inkSecondary
                    )
                }
                TextButton(
                    onClick = onGoConnect,
                    modifier = Modifier.testTag("channel_connector_dialog_connect")
                ) {
                    Text(
                        text = L10n.string("channel.connector.goConnect", locale),
                        style = TypeFace.label(13.5f),
                        color = Palette.accent
                    )
                }
                TextButton(
                    onClick = onContinue,
                    modifier = Modifier.testTag("channel_connector_dialog_continue")
                ) {
                    Text(
                        text = L10n.string("channel.connector.continue", locale),
                        style = TypeFace.heading(14f),
                        color = Palette.ink
                    )
                }
            }
        }
    )
}
