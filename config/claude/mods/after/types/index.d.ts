export type Mode = 'keep' | 'clear' | 'compact'
// flag: the one typed (--new or --clear), so the note can quote it back.
export type Task = { mode: Mode; text: string; flag?: string }

declare module 'claude-code' {
  interface PluginState {
    after: { queue: Task[]; armed: boolean }
  }
}
