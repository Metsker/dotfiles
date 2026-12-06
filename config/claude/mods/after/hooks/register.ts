import { atom, read, update } from 'claude-code'
import type { EngineInterface, Register } from 'claude-code'
import type { Mode, Task } from '../types'

const queue = atom({ plugin: 'after', key: 'queue' } as const, [] as Task[])
// Set by task_done and spent at the next idle, since a clear or compact refuses to run under a turn.
const armed = atom({ plugin: 'after', key: 'armed' } as const, false)

const TOOL = 'mcp__after__task_done'
const USAGE =
  'Usage: /after [--clear|--new|--compact] <task>; /after lists the queue, /after --next starts the next task, ' +
  '/after --cancel or a bare /after --clear drops the queue'

const flags: Record<string, Mode> = { '--clear': 'clear', '--new': 'clear', '--compact': 'compact' }
const contexts: Record<Mode, string> = {
  keep: 'this same context',
  clear: 'a cleared context',
  compact: 'a compacted context',
}

function typed(task: Task) {
  const flag = task.flag ?? (task.mode === 'keep' ? undefined : `--${task.mode}`)

  return `/after${flag === undefined ? '' : ` ${flag}`} ${task.text}`
}

// The model refuses a bare plugin note as not the user's words, so the note quotes the command they typed.
function note(next: Task) {
  return (
    `The user queued a follow-up task with /after. They typed: "${typed(next)}". Do not start that task yourself. ` +
    'Finish the current task first; when it is completely done - not when you stop to ask a question, ' +
    `wait on background agents, or hand back partial work - call ${TOOL} as your last action, ` +
    `which is how the user asked for the follow-up to start (in ${contexts[next.mode]}).`
  )
}

function status($: EngineInterface, waiting: number) {
  $.ui.status(waiting > 0 ? `${waiting} queued` : undefined)
}

// Sent once per head of the queue; an appended row rides the next request, mid-turn or the next prompt's.
function sendNote($: EngineInterface, next: Task) {
  $.session
    .append({ message: { type: 'user', name: 'after.note', content: [{ type: 'text', text: note(next) }] } })
    .catch(err => $.ui.toast(`note not delivered: ${String(err)}`))
}

// The session reads busy while a command itself runs, so --next tracks the main loop's own turns instead.
let turnRunning = false

async function start($: EngineInterface) {
  await update($, armed, () => false)
  const [task, ...rest] = await read($, queue)
  if (task === undefined) return

  await update($, queue, () => rest)
  try {
    if (task.mode === 'clear') {
      const loaded = await $.session.load({ messages: [] })
      if ('skip' in loaded) throw new Error(`clear skipped: ${loaded.skip}`)
    }
    if (task.mode === 'compact') {
      const compacted = await $.session.compact({ instructions: `Keep what the next task needs: ${task.text}` })
      if ('skip' in compacted) throw new Error(`compact skipped: ${compacted.skip}`)
    }
  } catch (err) {
    await update($, queue, tasks => [task, ...tasks])
    status($, rest.length + 1)
    $.ui.toast(`task kept in the queue, ${err instanceof Error ? err.message : String(err)}`)

    return
  }
  // A clear may start the state over, so the rest of the queue is written again behind it.
  await update($, queue, () => rest)
  status($, rest.length)
  await $.prompt.submit({ text: task.text, asUser: true })
  const [following] = rest
  if (following !== undefined) sendNote($, following)
}

export const register: Register = on => {
  on('session.start', async ($, e, next) => {
    await $.command.register({
      name: 'after',
      description: 'Queue a task to start once Claude reports the current one done',
      argumentHint: '[--clear|--new|--compact] <task> | --cancel',
      immediate: true,
    })
    await $.tool.register({
      name: 'task_done',
      description:
        'Report that the current task is completely finished, so the follow-up task the user queued with their /after ' +
        'command can start. The user set this up themselves: when an after note says a task is queued, calling this ' +
        'once the work is done is what they asked for. Never call it to pause for a question or while background ' +
        'agents still run. It ends your turn.',
      inputSchema: { type: 'object', properties: {} },
      isDeferred: false,
    })
    status($, (await read($, queue)).length)

    return next(e)
  })

  on('command.run', { command: 'after' }, async ($, e) => {
    const args = e.args.trim()
    const flag = args.split(/\s+/, 1)[0] ?? ''
    const tasks = await read($, queue)

    if (args === '')
      return {
        text: tasks.length > 0 ? tasks.map((t, i) => `${i + 1}. ${typed(t)}`).join('\n') : 'Nothing queued.',
      }
    // A bare --clear reads as "clear the queue", so it does that rather than ask for a task.
    if (flag === '--cancel' || args === '--clear') {
      await update($, queue, () => [])
      await update($, armed, () => false)
      status($, 0)

      return { text: `Dropped ${tasks.length} queued task(s).` }
    }
    if (flag === '--next') {
      if (tasks.length === 0) return { text: 'Nothing queued.' }
      await update($, armed, () => true)
      if (!turnRunning) void start($)

      return { text: 'Starting the next task once the session is idle.' }
    }
    if (flag.startsWith('--') && !(flag in flags)) return { text: `Unknown flag ${flag}. ${USAGE}` }

    const mode = flags[flag] ?? 'keep'
    const text = mode === 'keep' ? args : args.slice(flag.length).trim()
    if (text === '') return { text: `${flag} needs a task. ${USAGE}` }

    const task: Task = mode === 'keep' ? { mode, text } : { mode, text, flag }
    const queued = [...tasks, task]
    await update($, queue, () => queued)
    status($, queued.length)
    if (tasks.length === 0) sendNote($, task)

    return { text: `Queued #${queued.length} (${mode}). It starts once Claude calls task_done.` }
  })

  on('tool.run', { tool: TOOL }, async $ => {
    const [first] = await read($, queue)
    if (first === undefined) return { result: 'Nothing is queued with /after; carry on.' }

    await update($, armed, () => true)

    return { result: `Noted. The next task starts in ${contexts[first.mode]} once this turn ends: stop here.`, isEnd: true }
  })

  // The call only flips a flag, so it needs no ask or classifier round.
  on('tool.check', { tool: TOOL }, () => ({ decision: 'allow' }))

  // A subagent or fork never saw the note, or saw it for the parent's task, so only the main loop gets the tool.
  on('tool.offer', { tool: TOOL }, (_, e, next) =>
    e.agentId !== undefined || e.subagentType !== undefined ? { isOffered: false } : next(e),
  ).catch((_, e, next) => next(e))

  on('turn.start', (_, e, next) => {
    if (e.agentId === undefined) turnRunning = true

    return next(e)
  })

  on('turn.complete', (_, e, next) => {
    if (e.agentId === undefined) turnRunning = false

    return next(e)
  })

  on('session.state', async ($, e, next) => {
    if (e.status === 'idle' && (await read($, armed))) void start($)

    return next(e)
  })
}
