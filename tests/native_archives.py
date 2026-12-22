"""Offline fixtures for the native ZIP gates. No native SDK or user profile needed."""

from importlib.machinery import SourceFileLoader
from importlib.util import module_from_spec, spec_from_loader
from pathlib import Path
import shutil
import sys
import tempfile
import unittest
from unittest.mock import patch

BIN = Path(__file__).resolve().parents[1] / "bin"
sys.path.insert(0, str(BIN))
loader = SourceFileLoader("native", str(BIN / "package-native"))
native = module_from_spec(spec_from_loader(loader.name, loader))
loader.exec_module(native)


class NativeArchives(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name) / "Release – Montréal"
        self.root.mkdir()

    @patch.object(native.subprocess, "check_output")
    def test_windows_plugins_and_helper(self, inspect):
        plugin = self.root / "plugins/platforms/qwindows.DLL"
        plugin.parent.mkdir(parents=True)
        plugin.touch()
        (self.root / "bin").mkdir()
        (self.root / "bin/Qt6Core.dll").touch()
        pe = b"file format pei-x86-64\r\n DLL Name: KERNEL32.dll\r\n DLL Name: QT6CORE.DLL\r\n"
        inspect.return_value = pe
        native.check_windows_runtime(self.root)
        self.assertEqual({call.args[0][-1] for call in inspect.call_args_list},
                         {"a-sports-app.exe", "a-sports-audio.exe", "Qt6Core.dll", plugin.name})
        inspect.side_effect = lambda cmd, cwd: b"file format pei-i386" if cwd == plugin.parent else pe
        with self.assertRaisesRegex(SystemExit, "qwindows"):
            native.check_windows_runtime(self.root)
        inspect.side_effect = None
        for missing in ("libwinpthread-1.dll", "Qt6Gui.dll"):
            inspect.return_value = pe + b"DLL Name: " + missing.encode()
            with self.assertRaisesRegex(SystemExit, missing.lower()):
                native.check_windows_runtime(self.root)

    @patch.object(native, "run")
    @patch.object(native.subprocess, "check_output")
    def test_mac_framework_and_plugin(self, inspect, run):
        framework = "QtCore.framework/Versions/A/QtCore"
        core = self.root / "Frameworks" / framework
        plugin = self.root / "PlugIns/platforms/libqcocoa.dylib"
        for path in (core, plugin):
            path.parent.mkdir(parents=True)
            path.write_bytes(b"\xca\xfe\xba\xbe")
        (self.root / "Info.plist").touch()
        (self.root / "MacOS").mkdir()
        libraries = ("binary:\n\t/usr/lib/libSystem.B.dylib (compatibility version 1.0.0)\n"
                     "\t/System/Library/Frameworks/AppKit.framework/Versions/C/AppKit\n"
                     f"\t@rpath/{framework} (compatibility version 6.0.0)\n")
        inspect.return_value = libraries + f"\t@executable_path/../Frameworks/{framework}\n"
        native.check_mac_runtime(self.root, "arm64")
        self.assertEqual(run.call_count, 4)
        for path in (core, plugin):
            run.assert_any_call("lipo", path, "-verify_arch", "arm64")
            inspect.assert_any_call(["otool", "-arch", "arm64", "-L", path], text=True)
        for external in ("/opt/homebrew/lib/codec.dylib", "/Users/Builder/Qt Kit/lib/QtCore",
                         "@loader_path/../../../missing", "@rpath/QtGui.framework/Versions/A/QtGui"):
            inspect.return_value = libraries + f"\t{external} (compatibility version 1.0.0)\n"
            with self.assertRaisesRegex(SystemExit, "install name"):
                native.check_mac_runtime(self.root, "x86_64")

    def test_windows_cleanup_before_publication(self):
        output = self.root / "verified"
        (self.root / "CMakeCache.txt").write_text("CMAKE_PROJECT_VERSION:STATIC=1.2.3\n")
        remove = shutil.rmtree

        def locked(path, *args, **kwargs):
            if Path(path).name == self.root.name:
                raise PermissionError("locked helper")
            remove(path, *args, **kwargs)

        def install(*args):
            if args[0] == "cmake":
                args[-1].mkdir()
                (args[-1] / "fixture").write_bytes(b"test")

        def save(archive, prefix, destination):
            self.assertEqual((prefix / "fixture").read_bytes(), b"test")
            destination.mkdir()
            shutil.copy(archive, destination)

        with patch.object(sys, "platform", "win32"), patch.object(native.platform, "machine", return_value="AMD64"), \
                patch.object(sys, "argv", ["package-native", str(self.root), str(output)]), \
                patch.object(native, "check_windows"), patch.object(native, "run", install), \
                patch.object(native, "save_candidate", save):
            with patch.object(shutil, "rmtree", locked), self.assertRaisesRegex(PermissionError, "locked"):
                native.main()
            self.assertFalse(output.exists())
            native.main()
            self.assertTrue((output / "a-sports-app-1.2.3-windows-x86_64.zip").is_file())


if __name__ == "__main__":
    unittest.main()
