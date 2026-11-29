export type Mode = 'off' | 'once' | 'session'

declare module 'claude-code' {
  interface PluginState {
    notify: { mode: Mode }
  }
}
