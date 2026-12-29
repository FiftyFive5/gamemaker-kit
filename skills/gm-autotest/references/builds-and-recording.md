# Command-line builds and recording

Verified on macOS with a 2026.1 runtime unless noted. The Windows path uses the same builder with
`Windows PackageZip`; check the first run there.

## Build problems

| Symptom | Cause and fix |
|---|---|
| Igor stops at random with an access violation (Apple silicon) | Set `DOTNET_ReadyToRun=0`. The runner does this. |
| The build "succeeds" but the game is broken | GML errors can leave a game file behind with exit code 0. Search the log for `Error : `. The runner does this. |
| The macOS runner crashes right at the start | `options.ini` must be in the same folder as `game.ios`. The runner copies it. |
| The game cannot find its files under `/private/tmp` on macOS | Pass the path as `/tmp/...`, or work inside the home folder. |
| `PackageZip` asks for a licence | Sign in once in the IDE. `Mac Compile` works without packaging. |
| A wrong runtime is picked | Pass `--runtime <folder>`; it is under `GameMakerStudio2*/Cache/runtimes`. |

`Mac Run` builds and then opens the game with the user's **real** save folder. Use `Mac Compile` and start the
runner yourself with `CFFIXED_USER_HOME=<empty folder>` to keep it isolated.

On Windows the save folder is `%LOCALAPPDATA%\<project name>`, which is why the test copy gets its own name.
Programs started from a Store-packaged app may see a redirected copy of that folder, so do not conclude that a
save file is missing without checking where the process really writes.

## Smooth trailers from a slow machine

Recording the screen drops frames. Rendering offline does not. In a throwaway copy of the project:

1. Replace `delta_time` and `current_time` with values derived from a frame counter (one frame = 1/60 s), so the
   game advances exactly one video frame per step however long that step takes.
2. Draw the world into a surface of the video's size. For a vertical video, change the camera's aspect ratio as
   well; do not crop.
3. Save each frame with `buffer_get_surface` + `buffer_save`, and join them:
   `cat frame_*.raw | ffmpeg -f rawvideo -pix_fmt rgba -s 1080x1920 -r 60 -i - out.mp4`
4. Sound cannot be recorded this way. Log each sound's name, frame number and gain, then mix the original files
   at those times.
5. Raw frames are huge (1080×1920 is about 8 MB each). Convert and delete them scene by scene.
