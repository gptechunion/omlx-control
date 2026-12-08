# Connect a personal oMLX LaunchAgent

This setup is optional and assumes oMLX and a compatible model are already installed. The controller never writes the job file, changes its executable or arguments, or manages the official app's own service. Use only one server on port 8000.

The controller looks for the label `org.local.omlx.inference` in your GUI session (`gui/<uid>`), the plist of the same name in `~/Library/LaunchAgents`, and `http://127.0.0.1:8000/health`. To reuse an existing job, check these settings; do not overwrite a working plist. Otherwise, create the directory if needed, copy the template to `~/Library/LaunchAgents/org.local.omlx.inference.plist`, and replace **both** `/absolute/path/...` values with your actual paths. `ProgramArguments` does not expand `~` or environment variables. If a path contains `&`, XML-escape it as `&amp;`.

```sh
plutil -lint "$HOME/Library/LaunchAgents/org.local.omlx.inference.plist"
```

Then open the menu and choose the **Start** action (for example, **Включить oMLX** in Russian). Menu labels depend on the controller’s [interface language](../README.md#interface-language). Check that the endpoint belongs to your configured oMLX service:

```sh
launchctl print "gui/$(id -u)/org.local.omlx.inference"
curl --fail --show-error http://127.0.0.1:8000/health
```

The **Stop** action (for example, **Выключить и освободить память** in Russian) stops and unregisters this job for the session, interrupting any active requests. It leaves the plist on disk. With `RunAtLoad` enabled, macOS can start the job again at the next login. Quit the controller if you just want to hide its icon without stopping the server. To remove this setup, stop the job first, then delete only the plist you created for it.

After changing the plist, use Stop and then Start to reload its definition; a kickstart of a registered job keeps its old definition. If the job was explicitly disabled in launchd, it must be enabled again before it can bootstrap. For startup diagnostics, you can add `StandardOutPath` and `StandardErrorPath` to the plist, pointing to absolute log paths in a directory you own and have already created.

## Template

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key>
  <string>org.local.omlx.inference</string>
  <key>ProgramArguments</key>
  <array>
    <string>/absolute/path/to/oMLX.app/Contents/MacOS/omlx-cli</string>
    <string>serve</string>
    <string>--host</string>
    <string>127.0.0.1</string>
    <string>--port</string>
    <string>8000</string>
    <string>--model-dir</string>
    <string>/absolute/path/to/models</string>
  </array>
  <key>RunAtLoad</key>
  <true/>
</dict>
</plist>
```
