"""Check both Mac profiles and payload selection without building an image."""
import importlib.util
import json
from pathlib import Path
import tempfile
import unittest

repo = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("installer_config", repo / "installer/configure.py")
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)


class InstallerConfigTests(unittest.TestCase):
    def test_select_live_kernel_preserves_modules_and_payload(self):
        with tempfile.TemporaryDirectory() as td:
            root = Path(td)
            modules = root / 'usr/lib/modules'
            for kernel in ('old', 'current'):
                directory = modules / kernel
                directory.mkdir(parents=True)
                for name in ('vmlinuz', 'initramfs.img', 'hardware.ko'):
                    (directory / name).write_text(kernel)
            payload = root / 'var/lib/containers/storage/payload'
            payload.mkdir(parents=True)
            (payload / 'initramfs.img').write_text('unchanged')
            module.select_live_kernel(root, 'current')
            for name in ('vmlinuz', 'initramfs.img'):
                self.assertEqual(list(modules.glob(f'*/{name}')), [modules / 'current' / name])
            self.assertEqual((modules / 'old/hardware.ko').read_text(), 'old')
            self.assertEqual((modules / 'current/hardware.ko').read_text(), 'current')
            self.assertEqual((payload / 'initramfs.img').read_text(), 'unchanged')

    def test_missing_selected_kernel_leaves_existing_boot_files(self):
        with tempfile.TemporaryDirectory() as td:
            root = Path(td)
            old = root / 'usr/lib/modules/old'
            old.mkdir(parents=True)
            (old / 'vmlinuz').write_text('old')
            with self.assertRaises(ValueError):
                module.select_live_kernel(root, 'missing')
            self.assertEqual((old / 'vmlinuz').read_text(), 'old')

    def generate(self, profile):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        root = Path(directory.name)
        kargs = root / "usr/lib/bootc/kargs.d"
        kargs.mkdir(parents=True)
        if profile == "macbookair7":
            (kargs / "silverletter.toml").write_text(
                (repo / "build_files/power/silverletter.toml").read_text())
            (kargs / "thunderbolt.toml").write_text(
                (repo / "build_files/thunderbolt-extension/silverletter-thunderbolt.toml").read_text())
        image = "silverletter-macbook9.1" if profile == "macbook9" else "silverletter-macbookair7.1"
        ref = f"ghcr.io/networkoctopus/{image}:latest"
        module.configure(root, profile, ref, "a" * 64)
        return root, ref

    def test_both_model_boot_entries(self):
        for profile in ("macbookair7", "macbook9"):
            with self.subTest(profile=profile):
                root, ref = self.generate(profile)
                config = json.loads((root / "usr/lib/bootc-image-builder/iso.yaml").read_text())
                for entry in config["grub2"]["entries"]:
                    args = entry["linux"].split()
                    self.assertTrue({"quiet", "rhgb", "enforcing=0"}.issubset(args))
                    self.assertTrue({"rd.plymouth=0", "plymouth.enable=0", "selinux=0"}.isdisjoint(args))
                    self.assertIn(f"root=live:CDLABEL={config['label']}", entry["linux"])
                    self.assertEqual("acpi_osi=!Darwin" in entry["linux"], profile == "macbookair7")
                    self.assertEqual("pci=hpbussize=8" in entry["linux"], profile == "macbookair7")
                self.assertNotIn("nomodeset", config["grub2"]["entries"][0]["linux"])
                self.assertIn("nomodeset", config["grub2"]["entries"][1]["linux"])

    def test_installs_production_payload(self):
        for profile in ("macbookair7", "macbook9"):
            root, ref = self.generate(profile)
            ks = (root / "usr/share/anaconda/interactive-defaults.ks").read_text()
            self.assertIn(f"--source-imgref=containers-storage:{ref}", ks)
            self.assertIn(f"--target-imgref={ref}", ks)
            self.assertNotIn("localhost/", ks)
            self.assertNotIn("enforcing=0", ks)
            for destructive_default in ("clearpart", "zerombr", "autopart"):
                self.assertNotIn(destructive_default, ks)
            self.assertEqual(json.loads((root / "usr/share/silverletter/installer/payload.json").read_text())["reference"], ref)

    def test_rejects_asahi(self):
        with tempfile.TemporaryDirectory() as td:
            with self.assertRaises(ValueError):
                module.configure(Path(td), "asahi", "ghcr.io/example/asahi:latest", "a" * 64)

if __name__ == "__main__":
    unittest.main()
