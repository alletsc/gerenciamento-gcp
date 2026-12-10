*\ Lista os e-mails únicos de usuários e contas de serviço que executaram consultas bem-sucedidas com referência a rj-superapp.rmi_dados_mestres.pessoa_fisica nos últimos 30 dias. A busca considera referências a tabelas e views nos jobs executados na região US por projetos da mesma organização do rj-superapp. Consultas atendidas pelo cache ficam fora do resultado.*/


SELECT DISTINCT
  j.user_email AS email
FROM `rj-superapp`.`region-us`.INFORMATION_SCHEMA.JOBS_BY_ORGANIZATION AS j
WHERE j.creation_time >= TIMESTAMP_SUB(CURRENT_TIMESTAMP(), INTERVAL 30 DAY)
  AND j.job_type = 'QUERY'
  AND j.state = 'DONE'
  AND j.error_result IS NULL
  AND j.user_email IS NOT NULL
  AND EXISTS (
    SELECT 1
    FROM (
      SELECT t.project_id, t.dataset_id, t.table_id
      FROM UNNEST(j.referenced_tables) AS t

      UNION ALL

      SELECT v.project_id, v.dataset_id, v.table_id
      FROM UNNEST(j.referenced_logical_views) AS v
    ) AS objeto
    WHERE objeto.project_id = 'rj-superapp'
      AND objeto.dataset_id = 'rmi_dados_mestres'
      AND objeto.table_id = 'pessoa_fisica'
  )
ORDER BY email;
