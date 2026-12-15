"""Small binary round trips and failure cases. Run from the repository root."""
import hashlib
import struct
import unittest
from pathlib import Path
from tempfile import TemporaryDirectory

from split_pack import HEADER, check_export, export_identity, group, read_pack, split, write_pack


def item(payload):
    return hashlib.md5(payload).digest(), memoryview(payload)


class WebPacks(unittest.TestCase):
    def setUp(self):
        directory = TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.file = Path(directory.name) / "test.pck"
        self.header = HEADER.pack(b"GDPC", 4, 4, 7, 2, 2, 112, 0).ljust(112, b"\0")
        self.entries = {"project.binary": item(b"\x12\x34\x56"),
                        "test with spaces": item(b"0" * 31), "é": item(b""),
                        "deck.png.import": item(b"aligned" * 16)}
        write_pack(self.file, self.header, self.entries)

    def test_table_order_and_alignment_are_stable(self):
        raw = self.file.read_bytes()
        header, actual = read_pack(self.file)
        self.assertEqual(actual, self.entries)
        self.assertEqual(HEADER.unpack_from(header)[-1] % 16, 0)
        write_pack(self.file, header, dict(reversed(self.entries.items())))
        self.assertEqual(raw, self.file.read_bytes())

    def test_changed_byte_fails_before_a_rebuild_can_ship(self):
        buf = bytearray(self.file.read_bytes())
        buf[len(self.header)] ^= 1
        self.file.write_bytes(buf)
        with self.assertRaisesRegex(ValueError, "Checksum mismatch"):
            read_pack(self.file)

    def test_unexpected_pack_format_and_directory_fail(self):
        original = self.file.read_bytes()
        for offset, value in [(4, 5), (20, 3), (32, len(original) + 1)]:
            buf = bytearray(original)
            struct.pack_into("<I", buf, offset, value)
            self.file.write_bytes(buf)
            with self.assertRaises(ValueError):
                read_pack(self.file)

    def test_export_check_reports_added_removed_and_stale_resources(self):
        expected = {"new.gdc": b"added", "same": b"x", "orders.gdc": b"new"}
        published = {"old.gdc": b"gone", "same": b"x", "orders.gdc": b"old"}
        with self.assertRaises(ValueError) as fault:
            check_export(published, expected)
        message = str(fault.exception)
        for part in ("missing new.gdc", "obsolete old.gdc", "stale orders.gdc", "build_web.sh"):
            self.assertIn(part, message)
        self.assertNotIn("same", message)
        check_export(expected, dict(reversed(expected.items())))

    def test_independent_uid_caches_require_the_same_paths_but_may_enumerate_them_differently(self):
        name = ".godot/uid_cache.bin"

        def cache(*rows):
            records = [struct.pack("<QI", uid, len(path)) + path for uid, path in rows]
            return {name: export_identity(name, item(struct.pack("<I", len(rows)) + b"".join(records)))}

        a, b = (5, b"res://ship.gd"), (3, b"res://chart.gd")
        check_export(cache(a, b), cache(b, a))
        for wrong in (cache(a), cache(a, (4, b[1])), cache((a[0], b[1]), (b[0], a[1]))):
            with self.assertRaisesRegex(ValueError, "stale .godot/uid_cache.bin"):
                check_export(cache(a, b), wrong)
        with self.assertRaisesRegex(ValueError, "Invalid Web UID table"):
            cache(a, a)

    def test_only_regenerated_glb_scenes_may_differ_between_imports(self):
        name = ".godot/imported/example.glb-123.scn"
        check_export({name: b"a"}, {name: b"b"})
        with self.assertRaisesRegex(ValueError, "missing"):
            check_export({}, {name: b"x"})
        for path in ("example.glb.import", "scenes/chart.scn", ".godot/imported/sky.png-123.ctex"):
            with self.subTest(path=path), self.assertRaisesRegex(ValueError, "stale"):
                check_export({path: b"a"}, {path: b"b"})

    def test_a_model_and_its_textures_stay_together_across_imports(self):
        for name, pack in (("ship", "models.pck"), ("cutter", "models-2.pck")):
            for suffix in [".glb-a1.scn", ".glb-b2.scn", "_shade.png-c3.ctex", "_deck_mask.png-d4.ctex"]:
                with self.subTest(model=name, suffix=suffix):
                    self.assertEqual(group(f".godot/imported/{name}{suffix}"), pack)

    def test_changing_one_model_leaves_the_other_downloads_intact(self):
        folder = self.file.parent
        ship = ".godot/imported/ship.glb-123.scn"
        other = ".godot/imported/cutter.glb-456.scn"
        art = ".godot/imported/ship_thumb.png-789.ctex"
        entries = {"project.binary": item(b"project"), ship: item(b"hull"),
                   other: item(b"cutter"), art: item(b"preview")}
        write_pack(self.file, self.header, entries)
        split(self.file, folder)
        packs = {p.name: p.read_bytes() for p in folder.glob("*.pck") if p != self.file}
        self.assertEqual(set(packs), {"index.pck", "models.pck", "models-2.pck", "portraits.pck"})
        entries[ship] = item(b"new hull")
        write_pack(self.file, self.header, entries)
        split(self.file, folder)
        changed = {name for name, data in packs.items() if (folder / name).read_bytes() != data}
        self.assertEqual(changed, {"models.pck"})

    def test_only_imported_models_and_recognition_textures_move(self):
        for name in ["assets/models/example.glb.import", "scenes/desk.scn",
                     ".godot/imported/chart.png-123.ctex", "assets/platforms/ship_plan.png.import"]:
            self.assertEqual(group(name), "index.pck")
        self.assertEqual(group(".godot/imported/ship.glb-123.scn"), "models.pck")
        self.assertEqual(group(".godot/imported/ship_shade.png-123.ctex"), "models.pck")
        self.assertEqual(group("assets/observer/shade/ship_shade.png.import"), "index.pck")
        self.assertEqual(group(".godot/imported/ship_deck_mask.png-123.ctex"), "models.pck")
        for kind in ["plan", "beauty", "thumb", "profile"]:
            self.assertEqual(group(f".godot/imported/ship_{kind}.png-123.ctex"), "portraits.pck")


if __name__ == "__main__":
    unittest.main()
