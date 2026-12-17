package com.tangsong404.reachnews.features.channels

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Check
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.tangsong404.reachnews.app.LocalAppLocale
import com.tangsong404.reachnews.design.NavTitle
import com.tangsong404.reachnews.design.Palette
import com.tangsong404.reachnews.design.Space
import com.tangsong404.reachnews.design.TypeFace
import com.tangsong404.reachnews.domain.CollectorSkill
import com.tangsong404.reachnews.domain.L10n

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun CollectorSkillPicker(
    skills: List<CollectorSkill>,
    selection: List<String>,
    onSelectionChange: (List<String>) -> Unit,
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
                    .padding(horizontal = Space.xl, vertical = Space.s),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Spacer(modifier = Modifier.width(48.dp))
                Box(modifier = Modifier.weight(1f), contentAlignment = Alignment.Center) {
                    NavTitle(text = L10n.string("collector.sources", locale))
                }
                TextButton(onClick = onDismiss) {
                    Text(
                        text = L10n.string("common.done", locale),
                        style = TypeFace.heading(14f),
                        color = Palette.ink
                    )
                }
            }

            if (skills.isEmpty()) {
                Text(
                    text = L10n.string("collector.empty", locale),
                    style = TypeFace.body(14f),
                    color = Palette.inkTertiary,
                    modifier = Modifier.padding(Space.xl)
                )
            } else {
                LazyColumn(modifier = Modifier.fillMaxWidth()) {
                    items(skills, key = { it.id }) { skill ->
                        val isSelected = selection.contains(skill.id)
                        Column(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clickable(enabled = skill.available || isSelected) {
                                    val next = if (isSelected) selection - skill.id else selection + skill.id
                                    onSelectionChange(next)
                                }
                        ) {
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .padding(horizontal = Space.xl, vertical = 14.dp),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(Space.m)
                            ) {
                                CollectorIconView(
                                    iconURLPath = skill.iconURLPath,
                                    size = 20.dp
                                )
                                Column(
                                    modifier = Modifier.weight(1f),
                                    verticalArrangement = Arrangement.spacedBy(2.dp)
                                ) {
                                    Text(
                                        text = skill.name,
                                        style = TypeFace.body(15f),
                                        color = if (skill.available) Palette.ink else Palette.inkTertiary
                                    )
                                    if (skill.description.isNotEmpty()) {
                                        Text(
                                            text = skill.description,
                                            style = TypeFace.footnote,
                                            color = Palette.inkTertiary,
                                            maxLines = 1,
                                            overflow = TextOverflow.Ellipsis
                                        )
                                    }
                                }
                                if (isSelected) {
                                    Icon(
                                        imageVector = Icons.Default.Check,
                                        contentDescription = null,
                                        tint = Palette.ink,
                                        modifier = Modifier.size(18.dp)
                                    )
                                }
                            }
                            HorizontalDivider(
                                modifier = Modifier.padding(horizontal = Space.xl),
                                thickness = 0.5.dp,
                                color = Palette.line
                            )
                        }
                    }
                }
            }
        }
    }
}
