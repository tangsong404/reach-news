package com.tangsong404.reachnews

import com.tangsong404.reachnews.data.dto.AskTurnDTO
import com.tangsong404.reachnews.data.dto.BriefDTO
import com.tangsong404.reachnews.data.dto.ChannelDTO
import com.tangsong404.reachnews.data.dto.CursorDTO
import com.tangsong404.reachnews.data.dto.FlexibleBool
import com.tangsong404.reachnews.data.dto.JSONDate
import com.tangsong404.reachnews.data.dto.MaterialDTO
import com.tangsong404.reachnews.data.dto.PageEnvelope
import com.tangsong404.reachnews.data.dto.RunDTO
import com.tangsong404.reachnews.domain.AskRole
import com.tangsong404.reachnews.domain.ChannelKind
import com.tangsong404.reachnews.domain.MissedReason
import com.tangsong404.reachnews.domain.RunState
import com.tangsong404.reachnews.domain.Schedule
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class DTODecodingTests {
    private val json = Json { ignoreUnknownKeys = true }

    @Test
    fun channelFixtureDecodesAllFields() {
        val envelope = json.decodeFromString<PageEnvelope<ChannelDTO>>(Fixture.text("channels"))
        assertFalse(envelope.items.isEmpty())

        val channels = envelope.items.map { it.toDomain() }
        val first = channels.first()

        assertEquals("AI 前沿", first.name)
        assertTrue(first.enabled)
        assertEquals(ChannelKind.CHANNEL, first.kind)
        assertEquals(listOf("08:00"), first.schedule.times(Schedule.Weekday.all[0]))
        assertEquals(2, first.connectorIDs.size)
        assertNotNull(first.lastBriefAt)
        assertEquals(1790910862.001, first.createdAt.toEpochMilli() / 1000.0, 0.01)
    }

    @Test
    fun channelFixtureCoversNullLastBriefAndEmptyConnectors() {
        val envelope = json.decodeFromString<PageEnvelope<ChannelDTO>>(Fixture.text("channels"))
        val channels = envelope.items.map { it.toDomain() }

        assertTrue(channels.any { it.lastBriefAt == null })
        assertTrue(channels.any { it.connectorIDs.isEmpty() })
    }

    @Test
    fun briefFixtureDecodesSectionsAndEntries() {
        val envelope = json.decodeFromString<PageEnvelope<BriefDTO>>(Fixture.text("briefs"))
        val brief = envelope.items.map { it.toDomain() }.first()

        assertEquals("模型竞赛进入下半场：三家同时放出长上下文版本", brief.title)
        assertEquals(3, brief.sections.size)
        assertEquals("重点", brief.sections.first().title)
        assertEquals(2, brief.sections.first().entries.size)
        assertEquals(3, brief.sections.first().entries.first().materialIDs.size)
        assertEquals(10, brief.materialCount)
        assertFalse(brief.memorySummary.isEmpty())
    }

    @Test
    fun materialFixtureKeepsContentButNeverRendersIt() {
        val envelope = json.decodeFromString<PageEnvelope<MaterialDTO>>(Fixture.text("materials"))
        val materials = envelope.items.mapNotNull { it.toDomain() }

        assertFalse(materials.isEmpty())
        val first = materials.first()
        assertEquals("news.ycombinator.com", first.host)
        assertFalse(first.content.isEmpty())
    }

    @Test
    fun runFixtureDecodesStatesAndMissedReasons() {
        val envelope = json.decodeFromString<PageEnvelope<RunDTO>>(Fixture.text("runs"))
        val runs = envelope.items.map { it.toDomain() }

        assertTrue(runs.any { it.state == RunState.PUBLISHED })
        assertTrue(runs.any { it.state == RunState.MISSED })
        assertTrue(runs.any { it.state == RunState.FAILED })

        val missed = runs.first { it.state == RunState.MISSED }
        assertEquals(MissedReason.NoMaterial, missed.missedReason)
        assertNull(runs.first { it.state == RunState.PUBLISHED }.missedReason)
    }

    @Test
    fun cursorFixtureDecodesLegacySnakeCase() {
        val payload = json.decodeFromString<CursorDTO>(Fixture.text("cursor")).toDomain()

        assertFalse(payload.briefs.isEmpty())
        assertFalse(payload.channels.isEmpty())
        assertTrue(payload.briefs.first().channelID.startsWith("chn_"))
        assertNotNull(payload.latestBriefAt)
    }

    @Test
    fun cursorDecodesNewCamelCaseShape() {
        val raw = """
            {"briefs":[{"id":"brf_1","channelId":"chn_1","title":"t","createdAt":"2026-11-20T02:01:50.774Z"}],
             "channels":[{"id":"chn_1","name":"AI","enabled":true,"updatedAt":"2026-11-20T02:01:50.774Z"}]}
        """.trimIndent()
        val payload = json.decodeFromString<CursorDTO>(raw).toDomain()

        assertEquals("chn_1", payload.briefs.first().channelID)
        assertEquals(true, payload.channels.first().enabled)
        assertEquals("AI", payload.channels.first().name)
    }

    @Test
    fun askFixtureNormalizesSnakeCaseCreatedAt() {
        val envelope = json.decodeFromString<PageEnvelope<AskTurnDTO>>(Fixture.text("ask"))
        val turns = envelope.items.map { it.toDomain() }

        assertFalse(turns.isEmpty())
        assertEquals(AskRole.USER, turns.first().role)
        assertTrue(turns.any { it.role == AskRole.ASSISTANT })
        assertTrue(turns.first().createdAt.epochSecond > 1_700_000_000L)
    }

    @Test
    fun errorFixtureCoversAllKnownCodes() {
        val root = json.parseToJsonElement(Fixture.text("errors")).jsonObject
        val errors = root["errors"]!!.jsonArray
        val codes = errors.mapNotNull { it.jsonObject["error"]?.jsonObject?.get("code")?.jsonPrimitive?.content }.toSet()

        assertEquals(
            setOf("unauthorized", "not_found", "invalid_input", "busy", "bad_request", "internal_error"),
            codes
        )
    }

    @Test
    fun flexibleBoolAcceptsIntegersAndBooleans() {
        @Serializable
        data class Wrapper(val a: FlexibleBool, val b: FlexibleBool, val c: FlexibleBool, val d: FlexibleBool)
        val decoded = json.decodeFromString<Wrapper>("""{"a":1,"b":0,"c":true,"d":false}""")
        assertTrue(decoded.a.value)
        assertFalse(decoded.b.value)
        assertTrue(decoded.c.value)
        assertFalse(decoded.d.value)
    }

    @Test
    fun timestampParsingHandlesMillisecondsAndPlainSeconds() {
        val withMillis = JSONDate.parse("2026-11-20T02:01:50.774Z")
        val withoutMillis = JSONDate.parse("2026-11-20T02:01:50Z")

        assertNotNull(withMillis)
        assertNotNull(withoutMillis)
        assertEquals(1795140110.774, withMillis!!.toEpochMilli() / 1000.0, 0.01)
        assertNull(JSONDate.parse(null))
        assertNull(JSONDate.parse(""))
        assertNull(JSONDate.parse("not-a-date"))
    }
}
