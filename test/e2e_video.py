"""Exercise the video controls through the menus. test/t_win.s checks the Metal layer."""
from pathlib import Path
import tempfile

from e2e_play import ESC, Game


def click(game, x, y):
    # 960 by 648 at Auto scale 2, coordinates in GUI pixels.
    game.send(f'mouse {2*x} {2*y}')
    game.wait()
    game.send('press 0 0')
    game.wait()


def run(folder):
    home = folder / 'home'
    home.mkdir()
    settings = home / 'options.txt'
    settings.write_text('enableVsync:true\nmaxFps:60\nguiScale:0\nrenderDistance:2\n')
    world = folder / 'world'
    game = Game(str(folder), str(world), '--seed', '1234', size=(960, 648))
    try:
        game.ready()
        game.wait(4)
        assert game.screen() == 0 and game.vit()['health'] > 0
        game.tap(ESC)
        assert game.screen() == 19, 'pause'
        click(game, 185, 171)
        assert game.screen() == 10, 'options'
        click(game, 160, 125)
        assert game.screen() == 11, 'video'
        click(game, 233, 70)      # Max Framerate, right end
        click(game, 320, 70)      # VSync
        click(game, 393, 231)     # Render Distance, right end
        game.tap(ESC)
        assert game.screen() == 10
        saved = settings.read_text().splitlines()
        for line in ('enableVsync:false', 'maxFps:260', 'renderDistance:24', 'guiScale:0'):
            assert line in saved, (line, [s for s in saved if s.startswith(line.split(':')[0] + ':')])
        game.tap(ESC)
        game.tap(ESC)
        assert game.screen() == 0
        assert game.quit() == 0 and (world / 'level.dat').is_file()
        print('Video settings saved. VSync off, Unlimited, 24 chunks, Auto GUI. Resumed and saved.')
    finally:
        game.kill()


if __name__ == '__main__':
    with tempfile.TemporaryDirectory() as tmp:
        run(Path(tmp))
