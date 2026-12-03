-- F10 (revisão): a prova de uma correção de registro (registro_jogo.prova_arquivo_id) é um arquivo
-- de evidência do mesmo bolão do jogo. Prova inexistente ou de outro bolão vira campo_invalido.

create function interno.conferir_prova_registro()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.prova_arquivo_id is not null and not exists (
    select 1
      from public.arquivo a
      join public.jogo j on j.id = new.jogo_id
      join public.lista_jogos l on l.id = j.lista_id
     where a.id = new.prova_arquivo_id
       and a.bolao_id = l.bolao_id
  ) then
    perform interno.falhar('campo_invalido', 'prova_arquivo_id');
  end if;
  return new;
end;
$$;

revoke execute on function interno.conferir_prova_registro() from public, anon, authenticated;

create trigger conferir_prova_registro
  before insert on public.registro_jogo
  for each row execute function interno.conferir_prova_registro();
