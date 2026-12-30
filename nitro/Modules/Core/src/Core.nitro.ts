import { iOS, type HybridObject } from 'nitro-core'

export * from '#nitro/Core'

@iOS({ language: 'swift', implementation: { className: 'HybridCore' } })
export declare class Core extends HybridObject {
  public constructor()
  // plugin: 'SaizenAuth' | 'SaizenPlayer' | 'SaizenModules' | 'SaizenTorrent'
  // args and result are JSON objects. Rejects with the plugin's message.
  invoke(plugin: string, method: string, argsJson: string): Promise<string>
  // Events: playbackProgress, playerAction, sourcesReady, downloadProgress
  setEventHandler(handler: (event: string, payloadJson: string) => void): void
  randomHex(bytes: number): string
}
