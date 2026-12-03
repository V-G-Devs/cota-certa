-- F10.1: buckets privados para fotos dos bilhetes e políticas de leitura por prefixo bolao_id.
-- O cliente nunca escreve direto no Storage (upload só por URL assinada emitida pela Edge).

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values
  ('bilhetes-originais', 'bilhetes-originais', false, 15728640, array['image/jpeg', 'image/png', 'image/webp']),
  ('bilhetes-publicos',  'bilhetes-publicos',  false, 15728640, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do update
  set public = excluded.public,
      file_size_limit = excluded.file_size_limit,
      allowed_mime_types = excluded.allowed_mime_types;

-- Original: apenas organizador e co-organizador (D-13.7).
create policy bilhetes_originais_leitura on storage.objects
  for select to authenticated
  using (
    case
      when bucket_id = 'bilhetes-originais'
        and (storage.foldername(name))[1] ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
      then interno.tem_papel(((storage.foldername(name))[1])::uuid, array['organizador', 'coorganizador'])
      else false
    end
  );

-- Versão borrada: membros do bolão (organizador, co-organizador e participante).
create policy bilhetes_publicos_leitura on storage.objects
  for select to authenticated
  using (
    case
      when bucket_id = 'bilhetes-publicos'
        and (storage.foldername(name))[1] ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
      then interno.tem_papel(((storage.foldername(name))[1])::uuid, array['organizador', 'coorganizador', 'participante'])
      else false
    end
  );
