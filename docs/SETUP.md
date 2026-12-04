# Setup on a fresh Windows 10/11 x64 machine

Following these steps alone must reach a passing test run.

## 1. Git for Windows (includes Git LFS)

Recorded versions: **Git 2.56.1.windows.1**, **git-lfs 3.8.1**.

1. Install Git for Windows from https://git-scm.com/download/win.
2. Run once:
   ```powershell
   git lfs install
   ```

## 2. Godot 4.7.2 stable (standard, not .NET)

1. Download from the official release https://github.com/godotengine/godot/releases/tag/4.7.2-stable:
   - `Godot_v4.7.2-stable_win64.exe.zip`
   - `SHA512-SUMS.txt`
2. Verify the zip:
   ```powershell
   (Get-FileHash .\Godot_v4.7.2-stable_win64.exe.zip -Algorithm SHA512).Hash.ToLower()
   ```
   The value must equal the line for that file in `SHA512-SUMS.txt`.
3. Extract to `D:\Tools\Godot\4.7.2\` so these exist:
   - `D:\Tools\Godot\4.7.2\Godot_v4.7.2-stable_win64.exe` (editor)
   - `D:\Tools\Godot\4.7.2\Godot_v4.7.2-stable_win64_console.exe` (headless/CLI)

   Another folder works; pass `-Godot <path to console exe>` to `tools/run_tests.ps1`.

## 3. Clone

```powershell
git clone https://github.com/mohi16/project-frostline.git
```

GUT 9.7.1 is committed under `addons/gut/`; nothing else to install. (It came from the GUT GitHub release tag `v9.7.1`, not the Asset Library.)

## 4. Run tests

```powershell
./tools/run_tests.ps1
```

Expected last line: `---- All tests passed! ----`, exit code 0.

## 5. Play

Open `project.godot` in the Godot editor, press F5.
