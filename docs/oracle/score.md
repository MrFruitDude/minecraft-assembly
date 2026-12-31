# Fixtures wanted by score.s

Horizon's own tests give the rules but no file or order from the original game. Two small recordings would settle that.
Everything stays in `build/fixtures2/score/`; it holds names we choose ourselves.

1. `scoreboard.dat`, written by the original server 26.4.1 after these commands in a new world:
   - `/scoreboard objectives add o00 dummy` to `o19`, and `/scoreboard players set p00 o00 0` to `p39 o00 39`
   - `/team add t00` to `t19`, and `/team join t00 p00` to `/team join t00 p39`
   - `/scoreboard objectives add styled dummy {"text":"S","color":"red"}`
   - `/scoreboard objectives modify styled numberformat styled {"bold":true,"color":"gold"}`
   - `/scoreboard objectives setdisplay sidebar o00`, `/scoreboard objectives setdisplay below_name styled`
   - `/team modify t00 prefix "["`, `/team modify t00 color red`, `/team modify t00 friendlyFire false`
   - `/save-all flush`
2. `list.txt`, the answers of the same server to `/scoreboard objectives list`, `/scoreboard players list`, `/team list` and
   `/team list t00`.

With these, `test/t_score.s` reads the file, writes it again and compares the bytes, and compares the four orders.
