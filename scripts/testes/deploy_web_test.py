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
