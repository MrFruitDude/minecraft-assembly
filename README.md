<img src="assets/icon.svg" width="64" height="64" alt="">

# minecraft-assembly

[Horizon](https://github.com/horizon-rust/horizon), the Rust version of Minecraft: Java Edition 26.4.1, rewritten in ARM64 assembly for macOS. Everything that runs on the processor is assembly. The shaders are Metal, because Apple documents no way to give its GPU machine code of your own. It links only libraries that come with macOS.

You can play survival, save and reopen worlds, join a server, and travel to the Nether and the End. On top of the port there are three extras, all off by default:

| Extra | What it does | Turn it on |
|---|---|---|
| [Ray traced light](docs/RAYTRACING.md) | Sun, lamps, water, stained glass and moving plants, traced in hardware and scaled up to the window | `MCASM_RT=1` |
| [Wormholes](docs/WORMHOLES.md) | Nether portals become a wormhole you walk through without a loading screen. Light bends by the equations in [James and others, 2015](https://arxiv.org/abs/1502.03809) | `MCASM_WORMHOLES=1` |
| [Distant terrain](docs/LOD.md) | Simplified land up to 1,000 chunks away, made from the seed | `MCASM_LOD=1000` |

```sh
MCASM_RT=1 MCASM_WORMHOLES=1 MCASM_LOD=1000 build/minecraft-asm-local --creative
```

It is not finished. Only the current dimension runs, so farms elsewhere pause while you are away. Trees and structures can differ where they overlap. [PORTING.md](PORTING.md) lists what is exact, what works and what is missing.

> **Known problem:** with `MCASM_RT=1` the GPU can hang now and then. The picture, also of other programs, stops for 0.1 to 0.5 seconds, then the game goes on without rays for a while and turns them on again. The cause is not found yet. [What is known](docs/RAYTRACING.md#when-the-gpu-hangs).

## You need your own Minecraft

No textures, sounds or other game files are included. The game reads them from the Minecraft 26.4.1 installed on your Mac, and does not start without it. If your Minecraft folder is somewhere unusual, set `MCASM_MINECRAFT_DIR`.

There are two builds:

| Command | Ownership check |
|---|---|
| `make` | You sign in with Microsoft, and the game asks Minecraft's servers whether your account owns the game, as Horizon does. This needs Mojang's approval of the app ID below. It has only been tested against a mock server so far. |
| `make local` | For your own Mac until that approval. The official game file must be installed here, but nobody checks that you bought it, so do not share this build. |

The sign-in app ID is built in. To use your own, register an Azure app that allows public client flows, apply for access to the Minecraft API, and build with `make MSA_CLIENT_ID=<id>`. Never use another project's ID.

## Play

You need an Apple silicon Mac and Xcode's command line tools.

```sh
make local
build/minecraft-asm-local
```

The first build also makes a data pack (blocks, recipes, loot, models) from your Minecraft install and puts it in `build/pack`. It holds Mojang's data, so keep it to yourself. `make pack` makes it again.

| Key | Action |
|---|---|
| W A S D, mouse | Move and look |
| Space | Jump, swim up, fly up. Twice: start or stop flying (creative) |
| Shift | Sneak, fly down |
| Control | Sprint |
| Left, right mouse button | Mine, place |
| 1 to 9, scroll | Choose a block |
| E | Inventory |
| T, / | Chat, commands (worlds with cheats) |
| F3 | Debug text |
| Esc | Pause and free the mouse |

For uncapped rendering, open **Options → Video Settings**, turn **VSync off** and set **Max Framerate → Unlimited**. Both controls take effect immediately. F3 shows how many frames the game renders and how many it asks macOS to present each second. The display still refreshes at its own rate. Choose a numeric limit to reduce power use.

**GUI Scale → Auto** adapts to the window. Render Distance goes up to **24 chunks**.

Options: `--creative`, `--seed N`, `--radius 2..24` (view distance in chunks), `--world DIR`, `--no-audio`. Worlds are saved in `~/Library/Application Support/minecraft-asm`. Worlds saved by Minecraft 26.4.1 or Horizon open too, but use a copy: new land comes from this game's own generator, and changes to it stay in the world.

## Speed

Measured on one M4 Max. Each row is the same work before and after, or in both programs.

| | before, or Horizon | now |
|---|---:|---:|
| New land after a teleport, view distance 12, until all of it is there | 1.56 s (Horizon) | 0.62 s |
| A search for a village that finds none, 100 chunks around | 17 s | 1.76 s |
| Lighting jobs for eight edits of one block | 72 | 16 |

One frame in 4K, standing still, view distance 16, drawn off the screen, medians of 3 or 4 starts:

| | rays off | first version with rays | rays now |
|---|---:|---:|---:|
| Noon | 0.55 ms | 3.5 ms | 3.8 ms |
| Dusk | not measured | 4.2 ms | 5.0 ms |

So rays are 9 to 21 percent slower per frame than in their first version. That pays for steady reflections, coloured glass and a correct view under water. Memory with rays went down by about a tenth, to 2.1 to 2.2 GiB; without them it is 1.1 GiB. In some of the noon starts the GPU hung (see above).

How the first table was measured, with the spread and what was left out, is in [docs/OPTIMISE.md](docs/OPTIMISE.md). [bench/](bench/README.md) compares the game with Horizon and Minecraft. Its whole-game numbers are not equal work, and it says why.

## Work on it

[docs/CONVENTIONS.md](docs/CONVENTIONS.md) has the rules, [docs/API.md](docs/API.md) every function, and [docs/PARITY.md](docs/PARITY.md) the design of the second stage. Horizon's source belongs in `reference/horizon`.

```sh
tools/t.sh rng jmath jobs              # one module's test
make build/minecraft-asm-harness && test/e2e.sh   # the whole game, offscreen
```

The tests that need the game's data say SKIP until `make local` has made the pack. Test servers need Mojang's EULA: set `MC_EULA=1` if you accept it.

Most of the code was written by AI agents (Claude), checked against values from Horizon's own code.

## Licence

Derived from Horizon and under the same licence, see [LICENSE](LICENSE) and [LICENSES](LICENSES). Not an official Minecraft product. Not approved by or associated with Mojang or Microsoft.
