// InterestingNotch status hook for OpenCode v2 / OpenChamber.
//
// Subscribes to session events and writes one small JSON file per OpenCode
// process into ~/Library/Application Support/InterestingNotch/openchamber-status/,
// which the notch app polls. Node built-ins only.

import { mkdirSync, renameSync, unlinkSync, writeFileSync } from "node:fs"
import { homedir } from "node:os"
import { join } from "node:path"

const STATUS_DIR = join(homedir(), "Library", "Application Support", "InterestingNotch", "openchamber-status")
const STATUS_FILE = join(STATUS_DIR, `${process.pid}.json`)
const HEARTBEAT_MS = 15_000
const SESSION_KEEP_MS = 30 * 60_000
// Tools that block on the user, like a permission prompt does.
const WAITING_TOOLS = /^(question|openchamber_secret|openchamber_render)$/

// Config reloads run setup() again in the same process; keep one live instance.
const GLOBAL_KEY = Symbol.for("interesting-notch-status")

export default {
  id: "interesting-notch-status",
  setup: async (ctx) => {
    const previous = globalThis[GLOBAL_KEY]
    if (previous) previous.stop()

    let stopped = false
    const sessions = previous?.sessions ?? new Map() // sessionID -> status
    const toolNames = new Map() // tool call id -> tool name
    const titles = new Map()
    let writeQueued = false

    const flush = () => {
      writeQueued = false
      if (stopped) return
      const now = Date.now()
      for (const [id, s] of sessions) if (now - s.updatedAt > SESSION_KEEP_MS) sessions.delete(id)
      const payload = {
        version: 1,
        pid: process.pid,
        heartbeat: now,
        sessions: [...sessions.entries()].map(([id, s]) => ({ id, ...s, title: titles.get(id) ?? null })),
      }
      try {
        mkdirSync(STATUS_DIR, { recursive: true })
        const tmp = `${STATUS_FILE}.tmp`
        writeFileSync(tmp, JSON.stringify(payload))
        renameSync(tmp, STATUS_FILE)
      } catch {
        // Best-effort: never break the agent over status output.
      }
    }

    const schedule = () => {
      if (writeQueued) return
      writeQueued = true
      queueMicrotask(flush)
    }

    const lookupTitle = (id) => {
      if (titles.has(id) || !ctx.session?.get) return
      titles.set(id, null)
      Promise.resolve(ctx.session.get({ sessionID: id }))
        .then((res) => {
          const info = res?.data ?? res
          if (info?.title) {
            titles.set(id, info.title)
            schedule()
          }
        })
        .catch(() => {})
    }

    const update = (id, patch) => {
      if (!id) return
      const prev = sessions.get(id) ?? { state: "idle", tool: null, parentID: null, finishedAt: null, startedAt: null }
      const next = { ...prev, ...patch, updatedAt: Date.now() }
      // startedAt marks when the current run began, for the elapsed-time readout.
      if (next.state === "idle" || next.state === "error") next.startedAt = null
      else if (!next.startedAt) next.startedAt = Date.now()
      sessions.set(id, next)
      lookupTitle(id)
      schedule()
    }

    const handle = (event) => {
      const d = event?.data ?? event?.properties ?? {}
      const id = d.sessionID
      switch (event?.type) {
        case "session.step.started":
          if (d.model?.providerID) update(id, { provider: d.model.providerID, model: d.model.id ?? null })
        // falls through
        case "session.execution.started":
        case "session.reasoning.started":
        case "session.text.started":
          if (sessions.get(id)?.state !== "waiting") update(id, { state: "thinking", tool: null })
          break
        case "session.tool.input.started": {
          if (d.id && d.name) toolNames.set(d.id, d.name)
          const name = d.name ?? null
          update(id, { state: name && WAITING_TOOLS.test(name) ? "waiting" : "tool", tool: name })
          break
        }
        case "session.tool.called": {
          const name = d.name ?? toolNames.get(d.id) ?? null
          update(id, { state: name && WAITING_TOOLS.test(name) ? "waiting" : "tool", tool: name })
          break
        }
        case "session.tool.success":
        case "session.tool.failed":
          if (d.id) toolNames.delete(d.id)
          update(id, { state: "thinking", tool: null })
          break
        case "permission.asked":
          update(id ?? d.request?.sessionID, { state: "waiting" })
          break
        case "permission.replied":
        case "permission.rejected": {
          const sid = id ?? d.request?.sessionID
          if (sessions.get(sid)?.state === "waiting") update(sid, { state: "thinking" })
          break
        }
        case "session.execution.succeeded":
        case "session.execution.interrupted":
          update(id, { state: "idle", tool: null, finishedAt: Date.now() })
          break
        case "session.execution.failed":
          update(id, { state: "error", tool: null })
          break
        case "session.deleted":
          if (id) {
            sessions.delete(id)
            schedule()
          }
          break
        default:
          break
      }
    }

    const heartbeat = setInterval(flush, HEARTBEAT_MS)
    heartbeat.unref?.()

    const instance = {
      sessions,
      stop() {
        stopped = true
        clearInterval(heartbeat)
      },
    }
    globalThis[GLOBAL_KEY] = instance

    if (!previous) {
      process.once("exit", () => {
        try { unlinkSync(STATUS_FILE) } catch {}
      })
    }

    flush()

    ;(async () => {
      try {
        for await (const event of ctx.event.subscribe({})) {
          if (stopped) break
          handle(event)
        }
      } catch (error) {
        console.warn("[interesting-notch-status] event stream ended:", error?.message ?? error)
      }
    })()
  },
}
