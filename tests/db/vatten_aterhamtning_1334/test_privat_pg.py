import os
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest
from unittest.mock import patch

from privat_pg import private_psql


class PrivatPg(unittest.TestCase):
    def setUp(self):
        directory = TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.root = Path(directory.name)
        self.socket = self.root / "socket"
        self.socket.mkdir()
        self.data = self.root / "pg"
        self.data.mkdir()
        self.environment = {"PGHOST": str(self.socket), "ZEUS_1334_PGDATA": str(self.data),
                            "PGHOSTADDR": "192.0.2.1", "PGSERVICE": "otillaten"}

    def test_samma_socket_utan_arvda_adresser(self):
        with patch.dict(os.environ, self.environment, clear=True), patch(
            "subprocess.check_output", return_value=f"{self.data}|160012|t\n"
        ) as read:
            command = private_psql()
        query = read.call_args.args[0]
        self.assertEqual(query[:-2], command)
        self.assertIn("current_setting('data_directory')", query[-1])
        self.assertEqual(command[command.index("-h") + 1], str(self.socket))
        for variable in ("PGHOSTADDR", "PGSERVICE", "PGSERVICEFILE", "PGOPTIONS"):
            self.assertEqual(command[command.index(variable) - 1], "-u")

    def test_fel_datakatalog_avbryter_fore_skrivning(self):
        with patch.dict(os.environ, self.environment, clear=True), patch(
            "subprocess.check_output", return_value=f"{self.root}|160012|t\n"
        ) as read:
            with self.assertRaises(ValueError):
                private_psql()
            self.assertEqual(read.call_count, 1)
            self.assertTrue(read.call_args.args[0][-1].startswith("select "))
