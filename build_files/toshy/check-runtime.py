#!/usr/bin/python3
"""Check compiled bindings and both Toshy GUI backends without a login session."""
import importlib
import subprocess
import sys

for name in ['dbus', 'lockfile', 'psutil', 'systemd.journal', 'watchdog', 'xkbcommon',
             'evdev', 'pywayland', 'PIL', 'sv_ttk', 'tkinter', 'xwaykeyz.config_api']:
    importlib.import_module(name)

# GTK 3 and GTK 4 must be checked in separate processes.
for requirements in [
    [('Gtk', '3.0'), ('AppIndicator3', '0.1')],
    [('Gtk', '4.0'), ('Adw', '1')],
]:
    subprocess.run([
        sys.executable, '-c',
        'import gi\n' + '\n'.join(
            f'gi.require_version({name!r}, {version!r}); '
            f'__import__("gi.repository", fromlist=[{name!r}])'
            for name, version in requirements
        ),
    ], check=True)
subprocess.run([sys.executable, '-m', 'pip', 'check'], check=True)
print('Toshy runtime bindings and GUI imports passed')
