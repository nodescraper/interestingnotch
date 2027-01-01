// InterestingNotch status hook for OpenCode v2 / OpenChamber.
//
// 1. Status: subscribes to session events and writes one small JSON file per
//    OpenCode process into
//    ~/Library/Application Support/InterestingNotch/openchamber-status/,
//    which the notch app polls.
// 2. Replies: the notch app drops reply requests into
//    ~/Library/Application Support/InterestingNotch/openchamber-replies/
//    (its sandbox has a write exception for that folder only). This hook
//    claims each file, checks it, and sends it with ctx.session.prompt.
//    No network port or password is involved.
//
// Node built-ins only.

import {
  mkdirSync,
  readdirSync,
  readFileSync,
  renameSync,
  unlinkSync,
  watch,
  writeFileSync,
} from "node:fs"
import { homedir } from "node:os"
import { basename, join } from "node:path"

const STATUS_DIR = join(homedir(), "Library", "Application Support", "InterestingNotch", "openchamber-status")
const STATUS_FILE = join(STATUS_DIR, `${process.pid}.json`)
const REPLY_DIR = join(homedir(), "Library", "Application Support", "InterestingNotch", "openchamber-replies")
const HEARTBEAT_MS = 15_000
const SESSION_KEEP_MS = 24 * 60 * 60_000 // idle sessions stay listed for a day
const MESSAGE_MAX_CHARS = 600
const REPLY_MAX_CHARS = 4_000
const REPLY_MAX_AGE_MS = 2 * 60_000
// Tools that block on the user, like a permission prompt does.
const WAITING_TOOLS = /^(question|openchamber_secret|openchamber_render)$/

// Config reloads run setup() again in the same process; keep one live instance.
const GLOBAL_KEY = Symbol.for("interesting-notch-status")

/** Short, human description of what a tool call is working on. */
const describeToolInput = (input) => {
  if (!input || typeof input !== "object") return null
  const path = input.filePath ?? input.path ?? input.file
  if (typeof path === "string" && path) return basename(path)
  if (typeof input.description === "string" && input.description) return input.description
  if (typeof input.pattern === "string" && input.pattern) return input.pattern
  if (typeof input.query === "string" && input.query) return input.query
  if (typeof input.url === "string" && input.url) return input.url
  if (typeof input.command === "string" && input.command) return input.command.split("\n")[0]
  return null
}

const clip = (text, max) => {
  if (typeof text !== "string") return null
  const t = text.trim()
  if (!t) return null
  return t.length > max ? `${t.slice(0, max - 1)}…` : t
}

export default {
  id: "interesting-notch-status",
  setup: async (ctx) => {
    const previous = globalThis[GLOBAL_KEY]
    if (previous) previous.stop()

    let stopped = false
    const sessions = previous?.sessions ?? new Map() // sessionID -> status
    const infos = previous?.infos ?? new Map() // sessionID -> { title, directory }
    const toolNames = new Map() // tool call id -> tool name
    const contextLimits = new Map() // "provider/model" -> context window
    let writeQueued = false

    const flush = () => {
      writeQueued = false
      if (stopped) return
      const now = Date.now()
      for (const [id, s] of sessions) if (now - s.updatedAt > SESSION_KEEP_MS) sessions.delete(id)
      const payload = {
        version: 2,
        pid: process.pid,
        heartbeat: now,
        canReply: true,
        sessions: [...sessions.entries()].map(([id, s]) => {
          const info = infos.get(id) ?? {}
          return {
            id,
            ...s,
            title: info.title ?? null,
            directory: info.directory ?? null,
            project: info.directory ? basename(info.directory) : null,
          }
        }),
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

    const lookupInfo = (id) => {
      if (infos.has(id) || !ctx.session?.get) return
      infos.set(id, {})
      Promise.resolve(ctx.session.get({ sessionID: id }))
        .then((res) => {
          const info = res?.data ?? res
          infos.set(id, {
            title: info?.title ?? null,
            directory: info?.location?.directory ?? null,
          })
          schedule()
        })
        .catch(() => {})
    }

    const loadContextLimits = async () => {
      try {
        const res = await ctx.model.list()
        const models = res?.data ?? res
        if (!Array.isArray(models)) return
        for (const m of models) {
          const limit = m?.limit?.context
          if (m?.providerID && m?.id && typeof limit === "number") {
            contextLimits.set(`${m.providerID}/${m.id}`, limit)
          }
        }
        schedule()
      } catch {}
    }

    const update = (id, patch) => {
      if (!id) return
      const prev = sessions.get(id) ?? {
        state: "idle",
        tool: null,
        toolDetail: null,
        parentID: null,
        finishedAt: null,
        startedAt: null,
        steps: 0,
        message: null,
        contextTokens: null,
        contextLimit: null,
      }
      const next = { ...prev, ...patch, updatedAt: Date.now() }
      // startedAt marks when the current run began, for the elapsed-time readout.
      if (next.state === "idle" || next.state === "error") next.startedAt = null
      else if (!next.startedAt) next.startedAt = Date.now()
      sessions.set(id, next)
      lookupInfo(id)
      schedule()
    }

    const handle = (event) => {
      const d = event?.data ?? event?.properties ?? {}
      const id = d.sessionID
      switch (event?.type) {
        case "session.execution.started":
          // A new run: reset the step counter.
          update(id, { state: "thinking", tool: null, toolDetail: null, steps: 0 })
          break
        case "session.step.started": {
          const prev = sessions.get(id)
          const patch = { steps: (prev?.steps ?? 0) + 1 }
          if (d.model?.providerID) {
            patch.provider = d.model.providerID
            patch.model = d.model.id ?? null
            const limit = contextLimits.get(`${d.model.providerID}/${d.model.id}`)
            if (limit) patch.contextLimit = limit
          }
          if (prev?.state !== "waiting") Object.assign(patch, { state: "thinking", tool: null, toolDetail: null })
          update(id, patch)
          break
        }
        case "session.reasoning.started":
        case "session.text.started":
          if (sessions.get(id)?.state !== "waiting") update(id, { state: "thinking", tool: null, toolDetail: null })
          break
        case "session.text.ended": {
          const message = clip(d.text, MESSAGE_MAX_CHARS)
          if (message) update(id, { message })
          break
        }
        case "session.step.ended": {
          const t = d.tokens
          if (t && typeof t === "object") {
            const used = (t.input ?? 0) + (t.cache?.read ?? 0) + (t.cache?.write ?? 0)
            if (used > 0) update(id, { contextTokens: used })
          }
          break
        }
        case "session.tool.input.started": {
          if (d.id && d.name) toolNames.set(d.id, d.name)
          const name = d.name ?? null
          update(id, { state: name && WAITING_TOOLS.test(name) ? "waiting" : "tool", tool: name, toolDetail: null })
          break
        }
        case "session.tool.called": {
          const name = d.name ?? toolNames.get(d.id) ?? null
          update(id, {
            state: name && WAITING_TOOLS.test(name) ? "waiting" : "tool",
            tool: name,
            toolDetail: clip(describeToolInput(d.input), 80),
          })
          break
        }
        case "session.tool.success":
        case "session.tool.failed":
          if (d.id) toolNames.delete(d.id)
          update(id, { state: "thinking", tool: null, toolDetail: null })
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
          update(id, { state: "idle", tool: null, toolDetail: null, finishedAt: Date.now() })
          break
        case "session.execution.failed":
          update(id, { state: "error", tool: null, toolDetail: null })
          break
        case "session.deleted":
          if (id) {
            sessions.delete(id)
            infos.delete(id)
            schedule()
          }
          break
        default:
          break
      }
    }

    // --- Replies from the notch -------------------------------------------

    const processReplies = () => {
      if (stopped) return
      let files
      try {
        files = readdirSync(REPLY_DIR).filter((f) => f.endsWith(".json"))
      } catch {
        return
      }
      for (const file of files) {
        const path = join(REPLY_DIR, file)
        let request
        try {
          request = JSON.parse(readFileSync(path, "utf8"))
        } catch {
          continue
        }
        // Only the OpenCode process that knows this session handles it.
        if (!request?.sessionID || !sessions.has(request.sessionID)) continue
        // Claim atomically so two processes never send the same reply.
        const claimed = `${path}.${process.pid}.claimed`
        try {
          renameSync(path, claimed)
        } catch {
          continue
        }
        try { unlinkSync(claimed) } catch {}

        const text = typeof request.text === "string" ? request.text.trim() : ""
        const age = Date.now() - (Number(request.createdAt) || 0)
        if (!text || text.length > REPLY_MAX_CHARS || age > REPLY_MAX_AGE_MS || age < -60_000) continue

        Promise.resolve(ctx.session.prompt({ sessionID: request.sessionID, text })).catch((error) => {
          console.warn("[interesting-notch-status] reply failed:", error?.message ?? error)
        })
      }
    }

    let replyWatcher = null
    try {
      mkdirSync(REPLY_DIR, { recursive: true })
      replyWatcher = watch(REPLY_DIR, () => processReplies())
    } catch {
      // Folder not writable yet; the heartbeat poll below retries.
    }

    const heartbeat = setInterval(() => {
      flush()
      processReplies()
    }, HEARTBEAT_MS)
    heartbeat.unref?.()

    const instance = {
      sessions,
      infos,
      stop() {
        stopped = true
        clearInterval(heartbeat)
        replyWatcher?.close()
      },
    }
    globalThis[GLOBAL_KEY] = instance

    if (!previous) {
      process.once("exit", () => {
        try { unlinkSync(STATUS_FILE) } catch {}
      })
    }

    flush()
    processReplies()
    void loadContextLimits()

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
