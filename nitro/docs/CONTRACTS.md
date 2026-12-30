# Shared contracts

## Core (`app-core`, `Modules/Core`)

```ts
export declare class Core extends HybridObject {
  public constructor()
  // plugin: 'SaizenAuth' | 'SaizenPlayer' | 'SaizenModules' | 'SaizenTorrent'
  // args and result are JSON objects. Rejects with the plugin's message.
  invoke(plugin: string, method: string, argsJson: string): Promise<string>
  // Events: playbackProgress, playerAction, sourcesReady, downloadProgress
  setEventHandler(handler: (event: string, payloadJson: string) => void): void
  randomHex(bytes: number): string
}
```

## Kit (`app-kit`, `Modules/Kit`)

T2 owns the exact API and documents it in `src/ui/README.md`.

## Logic (`src/lib`, `src/host`)

Existing `src/lib` exports keep their names. `src/host/install.ts` must be imported first.
