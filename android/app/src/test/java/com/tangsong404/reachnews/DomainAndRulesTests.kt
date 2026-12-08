package com.tangsong404.reachnews

import com.tangsong404.reachnews.data.BaseURLDefaults
import com.tangsong404.reachnews.data.Endpoint
import com.tangsong404.reachnews.data.dto.BriefDTO
import com.tangsong404.reachnews.data.dto.CursorDTO
import com.tangsong404.reachnews.data.dto.ErrorEnvelope
import com.tangsong404.reachnews.data.dto.PageEnvelope
import com.tangsong404.reachnews.design.ChannelTint
import com.tangsong404.reachnews.domain.APIError
import com.tangsong404.reachnews.domain.APIErrorCode
import com.tangsong404.reachnews.domain.AuthSession
import com.tangsong404.reachnews.domain.Brief
import com.tangsong404.reachnews.domain.BriefBody
import com.tangsong404.reachnews.domain.BriefFeed
import com.tangsong404.reachnews.domain.BriefParagraph
import com.tangsong404.reachnews.domain.BriefSegment
import com.tangsong404.reachnews.domain.Channel
import com.tangsong404.reachnews.domain.ChannelKind
import com.tangsong404.reachnews.domain.ChannelOwner
import com.tangsong404.reachnews.domain.DisplayTime
import com.tangsong404.reachnews.domain.FeedFilter
import com.tangsong404.reachnews.domain.FeedTimeFilter
import com.tangsong404.reachnews.domain.MissedReason
import com.tangsong404.reachnews.domain.Pagination
import com.tangsong404.reachnews.domain.PollingBaseline
import com.tangsong404.reachnews.domain.RunState
import com.tangsong404.reachnews.domain.Schedule
import com.tangsong404.reachnews.domain.ServiceTimeZone
import com.tangsong404.reachnews.features.briefdetail.MarkdownBlockBuilder
import com.tangsong404.reachnews.features.briefdetail.MarkdownBlockKind
import com.tangsong404.reachnews.state.ChannelColorStore
import com.tangsong404.reachnews.state.SettingsStore
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.Json
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.util.Locale

class DomainAndRulesTests {
    private val json = Json { ignoreUnknownKeys = true }

    @Before
    fun setUp() {
        DisplayTime.setZoneId(ServiceTimeZone.resolve(null))
    }

    @After
    fun tearDown() {
        DisplayTime.setZoneId(ServiceTimeZone.resolve(null))
    }

    @Test
    fun missedReasonKeepsUnknownValues() {
        assertEquals(MissedReason.NoMaterial, MissedReason.parse("no-material"))
        assertEquals(MissedReason.QueueTimeout, MissedReason.parse("queue-timeout"))
        assertEquals(MissedReason.ResumeWriting, MissedReason.parse("resume-writing"))
        assertEquals(MissedReason.Unknown("rate-limited"), MissedReason.parse("rate-limited"))
        assertEquals("rate-limited", MissedReason.parse("rate-limited")?.rawValue)
        assertNull(MissedReason.parse(null))
        assertNull(MissedReason.parse(""))
    }

    @Test
    fun errorCodeAndEnvelopeNormalization() {
        assertEquals(APIErrorCode.Unknown("teapot"), APIErrorCode.parse("teapot"))
        val busy = json.decodeFromString<ErrorEnvelope>("""{"error":{"code":"busy","message":"Channel has a run in progress"}}""")
        assertEquals(APIError.Busy("Channel has a run in progress"), busy.normalized)
        assertTrue(busy.normalized.isBusy)
    }

    @Test
    fun runStateThreeWaySplit() {
        assertTrue(RunState.QUEUED.isRunning)
        assertTrue(RunState.COLLECTING.isRunning)
        assertTrue(RunState.WRITING.isRunning)
        assertFalse(RunState.PUBLISHED.isRunning)
        assertTrue(RunState.PUBLISHED.producedBrief)
        assertFalse(RunState.MISSED.isRunning)
        assertFalse(RunState.MISSED.producedBrief)
        assertFalse(RunState.FAILED.isRunning)
    }

    @Test
    fun channelEditabilityFollowsOwner() {
        val mine = makeChannel(owner = ChannelOwner.CREATOR, published = false, subscribed = false)
        assertTrue(mine.canEdit)
        assertFalse(mine.canSubscribe)
        assertFalse(mine.canUnsubscribe)

        val subscribed = makeChannel(owner = ChannelOwner.SUBSCRIBER, published = true, subscribed = true)
        assertFalse(subscribed.canEdit)
        assertFalse(subscribed.canSubscribe)
        assertTrue(subscribed.canUnsubscribe)
        assertTrue(subscribed.isSubscription)

        val discoverable = makeChannel(owner = ChannelOwner.SUBSCRIBER, published = true, subscribed = false)
        assertFalse(discoverable.canEdit)
        assertTrue(discoverable.canSubscribe)
    }

    @Test
    fun channelTintAndPaletteMapping() {
        assertEquals(1, ChannelTint.paletteIndex("#2E7D5B"))
        assertEquals(1, ChannelTint.paletteIndex("#2e7d5b"))
        assertNull(ChannelTint.paletteIndex(""))
        assertNull(ChannelTint.paletteIndex(null))
        assertEquals("#2E7D5B", ChannelTint.paletteColorValue(1))
        assertEquals(2, ChannelTint.leastUsedIndex(listOf(0, 1)))

        val store = ChannelColorStore(InMemoryChannelColors())
        store.setColorIndex(0, "chn_display")
        val sub = makeChannel(owner = ChannelOwner.SUBSCRIBER, published = true, subscribed = true, color = "#B05A2A")
        assertEquals(2, store.displayIndex(sub.copy(id = "chn_display")))
    }

    @Test
    fun paginationAndBaselineRules() {
        assertEquals(20, Pagination.sanitizedLimit(0))
        assertEquals(100, Pagination.sanitizedLimit(1000))
        assertNull(Pagination.sanitizedCursor("-5"))
        assertEquals("40", Pagination.sanitizedCursor("40"))
        assertEquals(listOf("limit" to "20"), Pagination.queryItems("0", 20))
        assertEquals(listOf("limit" to "40", "cursor" to "20"), Pagination.queryItems("20", 40))

        assertEquals("https://reachapi.niuma.art", BaseURLDefaults.parse("reachapi.niuma.art"))
        assertNull(BaseURLDefaults.parse("ftp://example.com"))

        val cursorPayload = json.decodeFromString<CursorDTO>(Fixture.text("cursor")).toDomain()
        val expected = cursorPayload.briefs.maxOf { it.createdAt }
        assertEquals(expected, PollingBaseline.next(null, cursorPayload))
        assertTrue(Endpoint.Cursor(null).queryItems.first().second.startsWith("1970-01-01"))
    }

    @Test
    fun displayTimeAndServiceTimeZone() = runTest {
        val instant = Instant.ofEpochMilli(1795140110774L)
        assertEquals("10:01", DisplayTime.clock(instant, Locale.SIMPLIFIED_CHINESE))

        val transport = StubTransport("""{"timeZone":"Asia/Tokyo"}""")
        val settings = SettingsStore(TestClient.make(transport))
        settings.load()
        assertEquals("Asia/Tokyo", settings.displayTimeZone)
        assertEquals("11:01", DisplayTime.clock(instant, Locale.SIMPLIFIED_CHINESE))
    }

    @Test
    fun scheduleCapAndAlarmRules() {
        var s = Schedule()
        val mon = Schedule.Weekday.all[0]
        for (h in 6..10) {
            s = s.withAddedTime(String.format(Locale.US, "%02d:00", h), mon)
        }
        assertEquals(5, s.times(mon).size)
        assertFalse(s.canAddTime(mon))
        s = s.withAddedTime("23:00", mon)
        assertEquals(5, s.times(mon).size)
    }

    @Test
    fun briefBodyAndMarkdownParsing() {
        val envelope = json.decodeFromString<PageEnvelope<BriefDTO>>(Fixture.text("briefs"))
        val briefs = envelope.items.map { it.toDomain() }
        assertTrue(briefs.any { it.hasReadableBody })
        assertTrue(briefs.any { it.body == null && it.displaySummary == null })

        val badLink = json.decodeFromString<BriefDTO>(
            """{"id":"b1","channelId":"c1","title":"t","body":{"paragraphs":[{"segments":[{"type":"link","text":"原文","url":"not a url"}]}]},"sections":[],"memorySummary":"m","createdAt":"2026-11-20T02:01:50.774Z"}"""
        ).toDomain()
        assertEquals(BriefSegment.Text("原文"), badLink.body?.paragraphs?.first()?.segments?.first())

        val md = """
            ## 结论

            本期值得看的是**两件事**，都跟 `OpenSSL` 有关。

            - 修复已经合入
            - 影响 EVP_EncodeBlock

            > 建议尽快升级。

            ```
            openssl version
            ```

            详见 [原文](https://e.test/openssl)。
        """.trimIndent()
        val blocks = MarkdownBlockBuilder.parseBlocks(md)
        assertTrue(blocks.any { it.kind == MarkdownBlockKind.Heading(2) })
        assertTrue(blocks.any { it.kind is MarkdownBlockKind.ListItem })
        assertTrue(blocks.any { it.kind == MarkdownBlockKind.BlockQuote })
        assertTrue(blocks.any { it.kind == MarkdownBlockKind.CodeBlock })
        assertTrue(blocks.any { it.kind == MarkdownBlockKind.Paragraph })

        val body = BriefBody(
            listOf(
                BriefParagraph(listOf(BriefSegment.Text("第一段"))),
                BriefParagraph(listOf(BriefSegment.Text("第二段")))
            )
        )
        assertEquals(2, MarkdownBlockBuilder.parseBlocks(body.toMarkdown()).size)
    }

    @Test
    fun feedFilterAndMerge() {
        val d20 = LocalDate.of(2026, 11, 20).atTime(8, 0).atZone(ZoneId.of("Asia/Shanghai")).toInstant()
        val d19 = LocalDate.of(2026, 11, 19).atTime(8, 0).atZone(ZoneId.of("Asia/Shanghai")).toInstant()
        val b1 = Brief("a", "chn_1", "模型竞赛", sections = emptyList(), memorySummary = "", createdAt = d20)
        val b2 = Brief("b", "chn_2", "算力价格", sections = emptyList(), memorySummary = "", createdAt = d19)

        val merged = BriefFeed.merge(listOf(b1), listOf(b1, b2))
        assertEquals(listOf("a", "b"), merged.map { it.id })
        assertEquals(listOf("a"), BriefFeed.search(merged, "模型").map { it.id })

        val filter = FeedFilter(time = FeedTimeFilter.CUSTOM, startDate = LocalDate.of(2026, 11, 20), endDate = LocalDate.of(2026, 11, 20))
        assertEquals(listOf("a"), BriefFeed.filtered(merged, "", filter).map { it.id })
        assertTrue(AuthSession("t", Instant.now().minusSeconds(1), "u").isExpired())
    }

    private fun makeChannel(
        owner: ChannelOwner,
        published: Boolean,
        subscribed: Boolean,
        color: String? = null
    ) = Channel(
        id = "chn_test",
        name = "测试频道",
        prompt = "p",
        tone = "t",
        schedule = Schedule(),
        enabled = true,
        connectorIDs = emptyList(),
        connectors = emptyList(),
        lastBriefAt = null,
        kind = ChannelKind.CHANNEL,
        published = published,
        owner = owner,
        subscribed = subscribed,
        subscriptionColor = color,
        subscriptionID = if (subscribed) "sub_test" else null,
        createdAt = Instant.EPOCH,
        updatedAt = Instant.EPOCH
    )
}
