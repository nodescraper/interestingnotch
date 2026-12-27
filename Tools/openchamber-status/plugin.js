// InterestingNotch status hook for OpenCode / OpenChamber.
//
// Loaded by OpenCode as a plugin (see README.md). It listens to session events
// and writes one small JSON file per OpenCode process into
//   ~/Library/Application Support/InterestingNotch/openchamber-status/
// which the notch app polls. Pure Node built-ins, no dependencies.

import { mkdirSync, renameSync, writeFileSync, unlinkSync } from "node:fs"
import { homedir } from "node:os"
import { join } from "node:path"

const STATUS_DIR = join(homedir(), "Library", "Application Support", "InterestingNotch", "openchamber-status")
const STATUS_FILE = join(STATUS_DIR, `${process.pid}.json`)
const HEARTBEAT_MS = 15_000
const FINISHED_KEEP_MS = 60_000
const SESSION_KEEP_MS = 30 * 60_000

export const InterestingNotchStatusPlugin = async () => {
  const sessions = new Map() // sessionID -> { state, tool, title, parentID, updatedAt, finishedAt }
  const waiting = new Map() // permissionID -> sessionID
  let writeQueued = false

  const flush = () => {
    writeQueued = false
    const now = Date.now()
    for (const [id, s] of sessions) {
      if (now - s.updatedAt > SESSION_KEEP_MS) sessions.delete(id)
    }
    const payload = {
      version: 1,
      pid: process.pid,
      heartbeat: now,
      sessions: [...sessions.entries()].map(([id, s]) => ({ id, ...s })),
    }
    try {
      mkdirSync(STATUS_DIR, { recursive: true })
      const tmp = `${STATUS_FILE}.tmp`
      writeFileSync(tmp, JSON.stringify(payload))
      renameSync(tmp, STATUS_FILE)
    } catch {
      // Status is best-effort; never break the agent over it.
    }
  }

  const schedule = () => {
    if (writeQueued) return
    writeQueued = true
    queueMicrotask(flush)
  }

  const update = (id, patch) => {
    if (!id) return
    const prev = sessions.get(id) ?? { state: "idle", tool: null, title: null, parentID: null, finishedAt: null }
    sessions.set(id, { ...prev, ...patch, updatedAt: Date.now() })
    schedule()
  }

  const heartbeat = setInterval(flush, HEARTBEAT_MS)
  heartbeat.unref?.()

  const cleanup = () => {
    try { unlinkSync(STATUS_FILE) } catch {}
  }
  process.once("exit", cleanup)

  flush()

  return {
    event: async ({ event }) => {
      const p = event?.properties ?? {}
      switch (event?.type) {
        case "session.created": {
          const info = p.info ?? {}
          update(info.id, { state: "idle", title: info.title ?? null, parentID: info.parentID ?? null })
          break
        }
        case "session.status": {
          const type = p.status?.type
          if (type === "busy" || type === "retry") update(p.sessionID, { state: "thinking" })
          if (type === "idle") update(p.sessionID, { state: "idle", tool: null })
          break
        }
        case "session.idle":
          update(p.sessionID, { state: "idle", tool: null, finishedAt: Date.now() })
          break
        case "session.error":
          update(p.sessionID, { state: "error", tool: null })
          break
        case "session.deleted":
          if (p.info?.id) {
            sessions.delete(p.info.id)
            schedule()
          }
          break
        case "message.part.updated": {
          const part = p.part ?? {}
          const sessionID = part.sessionID ?? p.sessionID
          if (part.type === "tool") {
            const status = part.state?.status
            if (status === "running" || status === "pending") {
              update(sessionID, { state: "tool", tool: part.tool ?? null })
            } else {
              update(sessionID, { state: "thinking", tool: null })
            }
          } else if (part.type === "reasoning" || part.type === "text") {
            update(sessionID, { state: "thinking", tool: null })
          }
          break
        }
        case "permission.asked": {
          const id = p.id ?? p.permission?.id
          const sessionID = p.sessionID
          if (id) waiting.set(id, sessionID)
          update(sessionID, { state: "waiting" })
          break
        }
        case "permission.replied": {
          const id = p.permissionID ?? p.id
          const sessionID = waiting.get(id) ?? p.sessionID
          if (id) waiting.delete(id)
          if (sessionID && sessions.get(sessionID)?.state === "waiting") {
            update(sessionID, { state: "thinking" })
          }
          break
        }
        default:
          break
      }
    },
  }
}

export default InterestingNotchStatusPlugin
