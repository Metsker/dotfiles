import { atom, read, update } from 'claude-code'
import type { EngineInterface, Register } from 'claude-code'
import type { Mode } from '../types'

const mode = atom({ plugin: 'notify', key: 'mode' } as const, 'off' as Mode)

const commands = {
  once: {
    description: 'Toggle a Telegram ping for the next finished turn and the permission prompts before it',
    on: 'Telegram notification on for the next finished turn - permission prompts until then go too.',
    label: 'Telegram once',
  },
  session: {
    description: 'Toggle Telegram pings for finished turns and permission prompts for this session',
    on: 'Telegram notifications on - finished turns and permission prompts go to Telegram until /notify-session again.',
    label: 'Telegram',
  },
} as const

// The file claude-notify (scripts/claude-notify.sh) looks for before it sends anything; it holds the mode.
async function flagPath($: EngineInterface, sessionId: string) {
  const runtime = (await $.env.get('XDG_RUNTIME_DIR')) ?? '/tmp'
  return `${runtime}/claude-notify/${sessionId}`
}

async function flagMode($: EngineInterface, flag: string): Promise<Mode> {
  if (!(await $.fs.exists(flag))) return 'off'

  return (await $.fs.read(flag)).trim() === 'once' ? 'once' : 'session'
}

export const register: Register = on => {
  on('session.start', async ($, e, next) => {
    for (const [name, { description }] of Object.entries(commands))
      await $.command.register({ name: `notify-${name}`, description, immediate: true })
    const current = await flagMode($, await flagPath($, await $.session.id()))
    await update($, mode, () => current)

    return next(e)
  })

  for (const m of ['once', 'session'] as const)
    on('command.run', { command: `notify-${m}` }, async $ => {
      const flag = await flagPath($, await $.session.id())
      if ((await read($, mode)) === m) {
        await $.process.run(['rm', '-f', flag])
        await update($, mode, () => 'off')

        return { text: 'Telegram notifications off.' }
      }
      await $.fs.write(flag, m)
      await update($, mode, () => m)

      return { text: commands[m].on }
    })

  // claude-notify deletes a once flag after the same check, but it runs async, so the footer cannot wait for it.
  on('classic.Stop', async ($, e, next) => {
    const agents = (e.background_tasks ?? []).filter(t => t.type !== 'shell' && t.type !== 'monitor')
    if (agents.length === 0 && (await read($, mode)) === 'once') await update($, mode, () => 'off')

    return next(e)
  })

  // A /clear ends the session under a new id, so the flag goes with the old one.
  on('session.end', async ($, e, next) => {
    await $.process.run(['rm', '-f', await flagPath($, e.sessionId)])
    await update($, mode, () => 'off')

    return next(e)
  })

  // The footer's mode labels are dim text only, so a green one means drawing the line ourselves.
  on('ui.render', { component: 'SessionMode' }, async ($, e, next) => {
    const current = await read($, mode)
    if (current === 'off') return next(e)

    const { Text } = $.ui.resolve(e)
    const label = <Text color="success">{commands[current].label}</Text>
    const { modes } = e.props
    if (modes.length === 0) return label

    return (
      <Text>
        <Text dimColor>{`${modes.join(' & ')} & `}</Text>
        {label}
      </Text>
    )
  })
}
