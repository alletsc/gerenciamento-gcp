/*Métricas de Uso e Governança do BigQuery por Projeto

Consolida, em nível de projeto GCP (113 projetos monitorados), a quantidade de datasets ativos, o volume de consultas e o total de usuários únicos no BigQuery nos últimos 30 dias (configurável até 180 dias), utilizando as views organizacionais INFORMATION_SCHEMA.JOBS_BY_ORGANIZATION e INFORMATION_SCHEMA.TABLE_STORAGE_BY_ORGANIZATION (região us).

Métricas retornadas por projeto:

Datasets: total de datasets ativos com tabelas (qtd_datasets) e quantos desses datasets foram efetivamente consultados no período (datasets_consultados).
Visão Executor (Billing/Jobs): total de consultas executadas no projeto (consultas_executadas) e usuários únicos executores, segmentados entre humanos e contas de serviço (usuarios_executores, executores_humanos, executores_sa).
Visão Dono do Dado (Consumo): total de consultas que leram tabelas do projeto, inclusive a partir de outros projetos (consultas_aos_dados), e usuários únicos consumidores segmentados entre humanos e contas de serviço (usuarios_consumidores, consumidores_humanos, consumidores_sa).

Premissas: considera apenas jobs QUERY finalizados com sucesso (state = 'DONE' e error_result IS NULL), desconsidera jobs pais do tipo SCRIPT para evitar duplicidade e ignora datasets temporários/anônimos (_*). Requer permissões de leitura de metadados e jobs no nível da organização (roles/bigquery.resourceViewer e roles/bigquery.metadataViewer).*/






DECLARE projetos ARRAY<STRING> DEFAULT [
  'rj-cgm', 'rj-cgm-dev', 'rj-cor-dev', 'rj-cvl', 'rj-cvl-dev', 'rj-escritorio',
  'rj-escritorio-dev', 'rj-gabinete', 'rj-rioaguas', 'rj-rioaguas-dev', 'rj-seconserva',
  'rj-seconserva-dev', 'rj-seop', 'rj-seop-dev', 'rj-setur', 'rj-setur-dev', 'rj-siurb',
  'rj-sma', 'rj-sma-dev', 'rj-smac', 'rj-smac-dev', 'rj-smdue', 'rj-smfp', 'rj-smfp-dev',
  'rj-smi-dev', 'rj-spm-rio', 'rj-cetrio', 'rj-cetrio-dev', 'rj-cgm-sirg', 'rj-cor',
  'rj-impatech', 'rj-ipp', 'rj-ipp-dev', 'rj-ivisa', 'rj-ivisa-dev', 'rj-multirio',
  'rj-multirio-dev', 'rj-pgm', 'rj-riosaude', 'rj-smfp-egp', 'rj-smi', 'rj-comunicacao',
  'rj-comunicacao-dev', 'rj-iplanrio-sandbox', 'rj-datalab-sandbox', 'rj-rec-rio',
  'rj-rec-rio-dev', 'rj-agent-cgm-triagem-nf', 'rj-agent-seconserva-chatbot',
  'rj-agent-smtr-triagem-recurso', 'rj-caio', 'rj-crm-registry', 'rj-crm-registry-dev',
  'rj-identidade-carioca', 'rj-iplanrio', 'rj-pic-dev', 'rj-rmi', 'rj-rmi-dev',
  'rj-siafic-dev', 'rj-chatbot', 'rj-chatbot-dev', 'rj-gitlab', 'rj-ia-desenvolvimento',
  'rj-identidade-carioca-staging', 'rj-iplanrio-dia', 'rj-iplanrio-ia-dev',
  'rj-iplanrio-terraform', 'rj-superapp', 'rj-superapp-staging', 'rj-segovi',
  'rj-segovi-dev', 'rj-sme', 'rj-sme-dev', 'rj-smas', 'rj-smas-dev', 'rj-civitas',
  'rj-civitas-dev', 'rj-sms', 'rj-sms-cit', 'rj-sms-dev', 'rj-sms-geral',
  'rj-sms-sandbox', 'rj-sms-subg', 'rj-sms-subgeral', 'rj-sms-subhue', 'rj-sms-subpav',
  'rj-sms-visitare', 'rj-segur', 'rj-ssm', 'rj-ssm-dev', 'rj-externo-mprj', 'rj-smtr',
  'rj-smtr-cct', 'rj-smtr-dev', 'rj-smtr-mobirio', 'rj-smtr-private', 'rj-smtr-sandbox',
  'rj-smtr-staging', 'rj-smtr-subg-497113', 'rj-smtr-subtt', 'rj-sme-danfe-ai',
  'rj-sme-danfe-ai-dev', 'rj-sme-danfe-ai-staging', 'rj-precipitacao',
  'rj-mapa-realizacoes', 'rj-mapa-realizacoes-dev', 'rj-crm-sirg', 'rj-nf-agent',
  'rj-cmp', 'rj-rio-models-sandbox', 'rj-suptm', 'rj-teste-terraform', 'rj-tm-sandbox'
];

WITH datasets_ativos AS (
  SELECT DISTINCT
    project_id AS projeto,
    table_schema AS dataset_id
  FROM `region-us`.INFORMATION_SCHEMA.TABLE_STORAGE_BY_ORGANIZATION
  WHERE NOT deleted
    AND project_id IN UNNEST(projetos)
),

datasets_por_projeto AS (
  SELECT
    projeto,
    COUNT(*) AS qtd_datasets
  FROM datasets_ativos
  GROUP BY projeto
),

jobs_base AS (
  SELECT
    project_id,
    CONCAT(project_id, ':', job_id) AS job_uid,
    user_email,
    referenced_tables
  FROM `region-us`.INFORMATION_SCHEMA.JOBS_BY_ORGANIZATION
  WHERE creation_time >= TIMESTAMP_SUB(CURRENT_TIMESTAMP(), INTERVAL 30 DAY) -- até 180 DAY
    AND job_type = 'QUERY'
    AND state = 'DONE'
    AND error_result IS NULL
    AND statement_type != 'SCRIPT'
),

por_executor AS (
  SELECT
    project_id AS projeto,
    COUNT(DISTINCT job_uid) AS consultas_executadas,
    COUNT(DISTINCT user_email) AS usuarios_executores,
    COUNT(DISTINCT IF(NOT ENDS_WITH(user_email, '.gserviceaccount.com'), user_email, NULL)) AS executores_humanos,
    COUNT(DISTINCT IF(ENDS_WITH(user_email, '.gserviceaccount.com'), user_email, NULL)) AS executores_sa
  FROM jobs_base
  WHERE project_id IN UNNEST(projetos)
  GROUP BY projeto
),

por_dono_dado AS (
  SELECT
    ref.project_id AS projeto,
    COUNT(DISTINCT IF(da.dataset_id IS NOT NULL, ref.dataset_id, NULL)) AS datasets_consultados,
    COUNT(DISTINCT j.job_uid) AS consultas_aos_dados,
    COUNT(DISTINCT j.user_email) AS usuarios_consumidores,
    COUNT(DISTINCT IF(NOT ENDS_WITH(j.user_email, '.gserviceaccount.com'), j.user_email, NULL)) AS consumidores_humanos,
    COUNT(DISTINCT IF(ENDS_WITH(j.user_email, '.gserviceaccount.com'), j.user_email, NULL)) AS consumidores_sa
  FROM jobs_base AS j
  CROSS JOIN UNNEST(j.referenced_tables) AS ref
  LEFT JOIN datasets_ativos AS da
    ON da.projeto = ref.project_id
   AND da.dataset_id = ref.dataset_id
  WHERE ref.project_id IN UNNEST(projetos)
    AND NOT STARTS_WITH(ref.dataset_id, '_')
    -- Descomente abaixo se quiser contar apenas queries rodadas PELO PRÓPRIO projeto nos seus datasets:
    -- AND j.project_id = ref.project_id
  GROUP BY projeto
)

SELECT
  p AS projeto,
  COALESCE(ds.qtd_datasets, 0) AS qtd_datasets,
  COALESCE(d.datasets_consultados, 0) AS datasets_consultados,
  COALESCE(e.consultas_executadas, 0) AS consultas_executadas,
  COALESCE(e.usuarios_executores, 0) AS usuarios_executores,
  COALESCE(e.executores_humanos, 0) AS executores_humanos,
  COALESCE(e.executores_sa, 0) AS executores_sa,
  COALESCE(d.consultas_aos_dados, 0) AS consultas_aos_dados,
  COALESCE(d.usuarios_consumidores, 0) AS usuarios_consumidores,
  COALESCE(d.consumidores_humanos, 0) AS consumidores_humanos,
  COALESCE(d.consumidores_sa, 0) AS consumidores_sa
FROM UNNEST(projetos) AS p
LEFT JOIN datasets_por_projeto AS ds ON ds.projeto = p
LEFT JOIN por_executor AS e ON e.projeto = p
LEFT JOIN por_dono_dado AS d ON d.projeto = p
ORDER BY consultas_aos_dados DESC, consultas_executadas DESC;
