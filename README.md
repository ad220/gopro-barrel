# MonkeyC GoPro Barrel

GoPro remote control library for Garmin ConnectIQ apps. Common code for the v5+ of my [GoPro remote widget](https://github.com/ad220/gopro-remote-connectiq) and a future remote control datafield. It also depends on [my helper library](https://github.com/ad220/ad220-monkey-helper).

I'm not using a Monkey Barrel to wrap this because they don't work with exclude annotations and that sucks.


## Install

0. Install [`ad220-monkey-helper`](https://github.com/ad220/ad220-monkey-helper#install) in your project

1. Add this repository as a submodule in your project. For example:
   ```bash
   git submodule add https://github.com/ad220/gopro-barrel libs/gopro-barrel
   ```

2. Add `gopro-barrel.jungle` in your compiler configuration's list of Jungle files. If you are using the VSCode extension, type `Ctrl+Shift+P` > "Open Workspace Settings" > search for "Monkey C: Jungle Files" > add the relative path (e.g. `monkey.jungle;libs/ad220-helper/ad220-helper.jungle;libs/gopro-barrel/gopro-barrel.jungle`)
