-- The coach's notes follow the new rice cup (20261229090000: 1 cup = 160 g, was 200 kcal = 155.04 g).
-- Only these words change; anything an admin rewrote stays.
update public.rag_documents
set body = replace(body, '1 cup = 200 kcal = 155.04 g', '1 cup = 160 g = about 206 kcal')
where name = 'rice-cups';

update public.rag_documents
set body = replace(body, 'The 1 cup of rice = 200 kcal value', 'The 1 cup of rice = 160 g value')
where name = 'targets-pending';
