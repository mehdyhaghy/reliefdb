import datetime as dt
import importlib.util
from pathlib import Path
import tempfile
import tarfile
import unittest
from unittest.mock import patch
spec = importlib.util.spec_from_file_location('worker', Path(__file__).with_name('worker.py'))
w = importlib.util.module_from_spec(spec)
spec.loader.exec_module(w)

class BackupTests(unittest.TestCase):
    def test_retention_keeps_thirty_days_and_at_least_five_per_kind(self):
        now = dt.datetime(2026, 9, 15, tzinfo=w.UTC)
        with tempfile.TemporaryDirectory() as d:
            root = Path(d)
            for kind, ext in [('database', 'dump'), ('app', 'tar.gz')]:
                for age in [1, 2, 3, 31, 40, 50, 60]:
                    (root / f'{kind}-{now-dt.timedelta(days=age):%Y%m%dT%H%M%SZ}.{ext}').write_bytes(b'backup')
            (root/'unknown.txt').write_text('keep')
            (root/'database-old.dump.partial').write_text('keep')
            w.prune(root, 'database', now)
            self.assertEqual(len(w.entries(root, 'database')), 5)
            self.assertEqual(len(w.entries(root, 'app')), 7)
            w.prune(root, 'app', now + dt.timedelta(days=100))
            self.assertEqual([s for s, _ in w.entries(root, 'app')], [now - dt.timedelta(days=a) for a in [1, 2, 3, 31, 40]])
            for age in range(4, 26):
                (root / f'database-{now-dt.timedelta(days=age):%Y%m%dT%H%M%SZ}.dump').write_bytes(b'backup')
            w.prune(root, 'database', now)
            self.assertEqual(len(w.entries(root, 'database')), 25)
            self.assertTrue((root/'unknown.txt').exists())
            self.assertTrue((root/'database-old.dump.partial').exists())

    def test_schedule_and_catchup(self):
        now=dt.datetime(2026,9,14,1,tzinfo=w.UTC)
        self.assertEqual(w.latest_due('database',now),dt.datetime(2026,9,13,2,tzinfo=w.UTC))
        self.assertEqual(w.latest_due('app',now),dt.datetime(2026,9,13,3,tzinfo=w.UTC))
        sunday=dt.datetime(2026,9,13,2,tzinfo=w.UTC)
        self.assertEqual(w.latest_due('app',sunday),dt.datetime(2026,9,6,3,tzinfo=w.UTC))

    def test_app_archive_has_source_and_uploads_but_no_secrets_or_backups(self):
        with tempfile.TemporaryDirectory() as d:
            root=Path(d);source=root/'source';storage=root/'storage';backups=root/'backups'
            for p in [source,storage,backups,source/'deploy/secrets',source/'storage']:
                p.mkdir(parents=True,exist_ok=True)
            (source/'app.rb').write_text('application')
            (source/'.env.production').write_text('secret')
            (source/'deploy/secrets/master.key').write_text('secret')
            (source/'storage/old.dump').write_text('excluded')
            (storage/'upload.jpg').write_bytes(b'photo')
            target=w.create_backup('app',backups,source,storage,dt.datetime.now(w.UTC))
            with tarfile.open(target) as archive:
                names=archive.getnames()
                self.assertIn('app/app.rb',names)
                self.assertIn('app/storage/upload.jpg',names)
                self.assertFalse(any('secret' in n or '.env' in n or 'old.dump' in n for n in names))
            self.assertFalse(list(backups.glob('*.partial')))

    def test_failed_dump_never_published_or_pruned(self):
        with tempfile.TemporaryDirectory() as d, patch.dict(w.os.environ,{'POSTGRES_DB':'test','POSTGRES_USER':'test','POSTGRES_PASSWORD':'test'}), patch.object(w.subprocess,'run',side_effect=RuntimeError('failed')):
            root=Path(d)
            old=root/'database-20200101T000000Z.dump';old.write_bytes(b'previous')
            with self.assertRaises(RuntimeError):w.create_backup('database',root,root,root,dt.datetime.now(w.UTC))
            self.assertEqual(list(root.iterdir()),[old])


DB_ENV = {'POSTGRES_DB': 'test', 'POSTGRES_USER': 'test', 'POSTGRES_PASSWORD': 'test'}


class Completed:
    def __init__(self, stdout=''):
        self.stdout = stdout


class BackupRequestTests(unittest.TestCase):
    def test_claim_uses_skip_locked_and_parses_result(self):
        with patch.dict(w.os.environ, DB_ENV), patch.object(w.subprocess, 'run', return_value=Completed('7|database\n')) as run:
            self.assertEqual(w.claim_request(), (7, 'database'))
        args, kwargs = run.call_args
        self.assertEqual(args[0][0], 'psql')
        self.assertIn('FOR UPDATE SKIP LOCKED', kwargs['input'])
        self.assertIn("status = 'queued'", kwargs['input'])

    def test_claim_returns_none_when_nothing_queued_or_database_unavailable(self):
        with patch.dict(w.os.environ, DB_ENV), patch.object(w.subprocess, 'run', return_value=Completed('')):
            self.assertIsNone(w.claim_request())
        with patch.dict(w.os.environ, DB_ENV), patch.object(w.subprocess, 'run', side_effect=w.subprocess.CalledProcessError(1, 'psql')):
            self.assertIsNone(w.claim_request())

    def test_finish_binds_values_as_psql_variables(self):
        with patch.dict(w.os.environ, DB_ENV), patch.object(w.subprocess, 'run', return_value=Completed()) as run:
            w.finish_request(9, 'done', filename="app-x.tar.gz'; DROP TABLE users; --")
        args, kwargs = run.call_args
        self.assertIn("filename=app-x.tar.gz'; DROP TABLE users; --", args[0])
        self.assertNotIn('DROP TABLE', kwargs['input'])
        self.assertIn(":'filename'", kwargs['input'])
        self.assertIn('request_id=9', args[0])

    def test_process_requests_runs_backup_and_records_result(self):
        now = dt.datetime(2026, 10, 8, 12, tzinfo=w.UTC)
        with tempfile.TemporaryDirectory() as d:
            root = Path(d)
            status = {}
            with patch.object(w, 'claim_request', side_effect=[(5, 'app'), None]), \
                 patch.object(w, 'create_backup', return_value=root / 'app-20261008T120000Z.tar.gz') as create, \
                 patch.object(w, 'finish_request') as finish:
                w.process_requests(root, root, root, status, clock=lambda: now)
            create.assert_called_once_with('app', root, root, root, now)
            finish.assert_called_once_with(5, 'done', filename='app-20261008T120000Z.tar.gz')
            self.assertTrue(status['app']['ok'])

    def test_process_requests_records_failure_without_details(self):
        with tempfile.TemporaryDirectory() as d:
            root = Path(d)
            status = {}
            with patch.object(w, 'claim_request', side_effect=[(6, 'database'), None]), \
                 patch.object(w, 'create_backup', side_effect=RuntimeError('password=secret')), \
                 patch.object(w, 'finish_request') as finish:
                w.process_requests(root, root, root, status)
            finish.assert_called_once_with(6, 'failed', error='RuntimeError')
            self.assertFalse(status['database']['ok'])
            self.assertNotIn('secret', str(status))

    def test_unknown_kind_is_failed_without_running_a_backup(self):
        with patch.object(w, 'claim_request', side_effect=[(8, 'everything'), None]), \
             patch.object(w, 'create_backup') as create, patch.object(w, 'finish_request') as finish:
            w.process_requests(Path('.'), Path('.'), Path('.'), {})
        create.assert_not_called()
        finish.assert_called_once_with(8, 'failed', error='UnknownKind')

if __name__=='__main__':unittest.main()
