"""Contratos de configuracao e execucao local do rollback, sem rede."""
from pathlib import Path
import os
import subprocess
import shutil
import unittest
import yaml

ROOT = Path(__file__).resolve().parents[2]

class DeployTest(unittest.TestCase):
    def test_workflows_nao_usam_vars_para_url_ou_chave_supabase(self):
        workflows = sorted((ROOT / '.github/workflows').glob('*.y*ml'))
        self.assertTrue(workflows)
        for workflow in workflows:
            with self.subTest(workflow=workflow.name):
                self.assertNotRegex(
                    workflow.read_text(encoding='utf-8'),
                    r'vars\s*\.\s*SUPABASE_(?:URL|ANON_KEY)\b',
                )

    def test_fumaca_usa_mesmos_secrets_do_build(self):
        for nome in ('ensaio', 'producao'):
            jobs = yaml.safe_load((ROOT / f'.github/workflows/deploy-{nome}.yml').read_text(encoding='utf-8'))['jobs']
            build = next(s['env'] for s in jobs['web']['steps'] if s.get('run') == 'bash scripts/lancamento/build_web.sh')
            smoke = jobs['fumaca']['steps'][-1]['env']
            for chave in ('SUPABASE_URL', 'SUPABASE_ANON_KEY'):
                self.assertEqual(smoke[chave], build[chave])

    def test_build_usa_url_publica_do_ambiente(self):
        # Ensaio de 10/12: sem URL_PUBLICA o app caia no padrao cotacerta.app e o convite do ensaio
        # apontava para um dominio que ainda nao existe.
        for nome in ('ensaio', 'producao'):
            jobs = yaml.safe_load((ROOT / f'.github/workflows/deploy-{nome}.yml').read_text(encoding='utf-8'))['jobs']
            build = next(s['env'] for s in jobs['web']['steps'] if s.get('run') == 'bash scripts/lancamento/build_web.sh')
            self.assertEqual(build.get('URL_PUBLICA'), '${{ vars.SITE_URL }}', nome)

    def _rodar_build(self, **extra):
        # flutter falso na fronteira do processo: grava os argumentos e para o script ali.
        tmp = Path(self.id().replace('.', '_'))
        pasta = ROOT / 'app' / 'build' / 'teste_build_web' / tmp.name
        pasta.mkdir(parents=True, exist_ok=True)
        registro = pasta / 'args.txt'
        registro.unlink(missing_ok=True)
        falso = pasta / 'flutter'
        falso.write_text(f'#!/usr/bin/env bash\nprintf "%s\\n" "$@" >> "{registro.as_posix()}"\n'
                         '[[ "$1" == build ]] && exit 7\nexit 0\n', encoding='utf-8', newline='\n')
        falso.chmod(0o755)
        env = dict(os.environ, PATH=f'{pasta.as_posix()}{os.pathsep}{os.environ["PATH"]}',
                   SUPABASE_URL='https://x.supabase.co', SUPABASE_ANON_KEY='publica',
                   CAPTCHA_SITE_KEY='captcha', VAPID_PUBLIC_KEY='vapid', **extra)
        env.pop('URL_PUBLICA', None) if 'URL_PUBLICA' not in extra else None
        r = subprocess.run([shutil.which('bash'), str(ROOT / 'scripts/lancamento/build_web.sh')],
                           env=env, text=True, capture_output=True)
        args = registro.read_text(encoding='utf-8').splitlines() if registro.exists() else []
        return r, args

    def test_build_web_exige_e_repassa_url_publica(self):
        r, args = self._rodar_build()
        self.assertEqual(r.returncode, 1)
        self.assertIn('URL_PUBLICA', r.stderr)
        self.assertEqual(args, [])
        r, args = self._rodar_build(URL_PUBLICA='https://cota-certa-ensaio.pages.dev')
        self.assertIn('--dart-define=URL_PUBLICA=https://cota-certa-ensaio.pages.dev', args)

    def test_rollback_apenas_uploads_concluidos(self):
        jobs = yaml.safe_load((ROOT / '.github/workflows/deploy-producao.yml').read_text(encoding='utf-8'))['jobs']
        for alvo in ('app', 'painel'):
            self.assertEqual(jobs['web']['outputs'].get(f'publicado_{alvo}'), '${{ steps.upload_' + alvo + '.outputs.publicado }}')
            marcador = next(s for s in jobs['web']['steps'] if s.get('id') == f'upload_{alvo}')
            self.assertEqual(marcador['if'], '${{ always() && steps.deploy_' + alvo + ".outcome == 'success' }}")
        script = jobs['rollback-web']['steps'][0]['run']
        for app, painel, esperado in (('', '', []), ('true', '', ['app']), ('', 'true', ['painel']), ('true', 'true', ['app', 'painel'])):
            env = dict(os.environ, PUBLICADO_APP=app, PUBLICADO_PAINEL=painel, PROJETO='app', PAINEL='painel', ANTERIOR='antes', ANTERIOR_PAINEL='antes', CLOUDFLARE_ACCOUNT_ID='fixture', CLOUDFLARE_API_TOKEN='fixture')
            # curl e substituido apenas na fronteira HTTP; executa o shell real do workflow.
            result = subprocess.run([shutil.which('bash'), '-c', 'curl() { echo "CHAMADA $*" >&2; };\n' + script], env=env, text=True, capture_output=True)
            chamadas = [l for l in result.stderr.splitlines() if l.startswith('CHAMADA')]
            self.assertEqual(len(chamadas), len(esperado))
            for alvo, chamada in zip(esperado, chamadas):
                self.assertIn(f'/projects/{alvo}/', chamada)

if __name__ == '__main__':
    unittest.main()
