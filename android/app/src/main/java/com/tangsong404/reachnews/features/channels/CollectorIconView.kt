package com.tangsong404.reachnews.features.channels

import android.content.Context
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Layers
import androidx.compose.material3.Icon
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import coil.ImageLoader
import coil.compose.SubcomposeAsyncImage
import coil.decode.SvgDecoder
import coil.request.ImageRequest
import com.tangsong404.reachnews.app.LocalAppEnvironment
import com.tangsong404.reachnews.data.SplitClientHelloSocketFactory
import com.tangsong404.reachnews.design.Palette
import com.tangsong404.reachnews.domain.CollectorSkill
import okhttp3.OkHttpClient
import java.net.URI

private object CollectorImageLoaderHolder {
    @Volatile
    private var instance: ImageLoader? = null

    fun get(context: Context): ImageLoader {
        return instance ?: synchronized(this) {
            instance ?: ImageLoader.Builder(context.applicationContext)
                .okHttpClient {
                    OkHttpClient.Builder()
                        .socketFactory(SplitClientHelloSocketFactory())
                        .build()
                }
                .components {
                    add(SvgDecoder.Factory())
                }
                .crossfade(true)
                .build()
                .also { instance = it }
        }
    }
}

fun resolveCollectorIconUrl(iconURLPath: String?, origin: String): String? {
    val raw = iconURLPath?.trim()?.takeIf { it.isNotEmpty() } ?: return null
    if (raw.startsWith("https://") || raw.startsWith("http://")) return raw
    return runCatching {
        val base = URI(origin.trimEnd('/') + "/")
        base.resolve(raw.trimStart('/')).toString()
    }.getOrNull()
}

@Composable
fun CollectorIconView(
    iconURLPath: String?,
    size: Dp = 18.dp,
    modifier: Modifier = Modifier
) {
    val env = LocalAppEnvironment.current
    val context = LocalContext.current
    val url = remember(iconURLPath, env.session.resolvedBaseURL) {
        resolveCollectorIconUrl(iconURLPath, env.session.resolvedBaseURL)
    }
    val imageLoader = remember(context) { CollectorImageLoaderHolder.get(context) }

    if (url == null) {
        Icon(
            imageVector = Icons.Outlined.Layers,
            contentDescription = null,
            tint = Palette.inkSecondary,
            modifier = modifier.size(size)
        )
    } else {
        SubcomposeAsyncImage(
            model = ImageRequest.Builder(context)
                .data(url)
                .build(),
            imageLoader = imageLoader,
            contentDescription = null,
            contentScale = ContentScale.Fit,
            loading = {
                Icon(
                    imageVector = Icons.Outlined.Layers,
                    contentDescription = null,
                    tint = Palette.inkTertiary,
                    modifier = Modifier.size(size * 0.75f)
                )
            },
            error = {
                Icon(
                    imageVector = Icons.Outlined.Layers,
                    contentDescription = null,
                    tint = Palette.inkSecondary,
                    modifier = Modifier.size(size * 0.75f)
                )
            },
            modifier = modifier.size(size)
        )
    }
}

@Composable
fun ConnectorIconStack(
    skills: List<CollectorSkill>,
    modifier: Modifier = Modifier
) {
    val shown = skills.take(4)
    if (shown.isEmpty()) return
    val badgeShape = RoundedCornerShape(4.dp)

    Row(
        modifier = modifier,
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.Start
    ) {
        shown.forEachIndexed { index, skill ->
            Box(
                modifier = Modifier
                    .offset(x = (-4 * index).dp)
                    .clip(badgeShape)
                    .background(Palette.surface)
                    .border(1.dp, Palette.lineStrong, badgeShape)
                    .padding(2.dp),
                contentAlignment = Alignment.Center
            ) {
                CollectorIconView(iconURLPath = skill.iconURLPath, size = 14.dp)
            }
        }
    }
}
