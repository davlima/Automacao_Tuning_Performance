# Oracle Memory Tuning Automation: AMM → ASMM

Automação CLI para migrar Oracle Database de **AMM (Automatic Memory Management)** para **ASMM (Automatic Shared Memory Management)** em ambientes Linux com constraint de memória.

## Problema

Fazer tuning de memória Oracle manualmente é **toil**:
- Executar script em múltiplas VMs = repetição
- Validar baseline (ANTES) vs final (DEPOIS) = error-prone
- Documentar métricas = propenso a inconsistência

## Solução

Este script automatiza end-to-end:

1. **PRÉ-CHECKS**: Captura baseline (ANTES) — parâmetros Oracle + SO
2. **TUNING**: Aplica configuração ASMM via SPFILE
3. **RESTART**: Shutdown/Startup seguro da instância
4. **VALIDAÇÃO**: Coleta métricas pós-restart (DEPOIS)
5. **RELATÓRIO**: Gera comparativo estruturado

## Uso Rápido

```bash
# Executar tuning em VM remota
./oracle_memory_tuning_26ai.sh -h 192.168.1.95 -u oracle -d orcl

# Opções
-h HOST        IP/hostname da VM (obrigatório)
-u USER        Usuário oracle (padrão: oracle)
-d DB_NAME     Nome da instância (obrigatório, ex: ODB26AI)
-o ORACLE_HOME ORACLE_HOME (opcional, auto-detecta se ausente)
```

**Saída**: Relatório estruturado em `./oracle_tuning_reports/tuning_report_*.txt`

## Pré-requisitos

- SSH acesso (sem senha) do host local → host remoto Oracle
- `sqlplus` disponível na VM remota (executável como usuário oracle)
- SPFILE ativo ou capaz de criar (não apenas PFILE)
- Permissão `ALTER SYSTEM` no banco

## Exemplo: Resultado Real (Oracle 26ai, 4GB RAM)

### ANTES (AMM)
```
memory_target:  1906 MB (dinâmico)
sga_target:     [automático]
pga_aggregate:  [automático]

Memória SO:     2.4 GiB usada
Swap:           37 MB usada
Comportamento:  Rebalanceamento dinâmico a cada segundo
```

### DEPOIS (ASMM)
```
memory_target:        0 (desativado)
sga_target:        1000 M (fixo)
pga_aggregate_target: 300 M (por sessão)
pga_aggregate_limit:    2 G (hard cap)

Memória SO:      1.9 GiB usada
Swap:            <50 MB (praticamente zero)
Comportamento:   Resistente ao OOM Killer, previsível
```

## Configuração Aplicada

Script aplica valores otimizados para **VM 4GB**:

| Parâmetro | Valor | Notas |
|---|---|---|
| MEMORY_TARGET | 0 | Desativa AMM |
| SGA_MAX_SIZE | 1000M | Máximo de SGA |
| SGA_TARGET | 1000M | Fixo, gerenciado automaticamente |
| PGA_AGGREGATE_TARGET | 300M | Dinâmico por sessão, ~77M por process |
| PGA_AGGREGATE_LIMIT | 2G | Hard cap, evita runaway |
| PROCESSES | 150 | Limita concorrência |

### Para ajustar (VM 8GB ou mais):
```sql
ALTER SYSTEM SET SGA_TARGET=2000M SCOPE=SPFILE;
ALTER SYSTEM SET PGA_AGGREGATE_TARGET=500M SCOPE=SPFILE;
ALTER SYSTEM SET PGA_AGGREGATE_LIMIT=4G SCOPE=SPFILE;
```

## Features

✅ **Captura baseline** (ANTES) automaticamente
✅ **Backup PFILE** antes de qualquer alteração
✅ **SSH remoto** — não precisa de acesso local ao Oracle
✅ **Idempotente** — roda múltiplas vezes sem problema
✅ **Relatório estruturado** — ANTES/DEPOIS lado a lado
✅ **Error handling** — valida SPFILE, instância, permissões
✅ **Output colorido** — fácil de ler em terminal

## Casos de Uso

| Cenário | Recomendação |
|---|---|
| **Lab/dev Oracle 4GB** | ✅ Use como-está |
| **Produção small (8-16GB)** | ⚠️ Adapte valores de SGA/PGA |
| **Produção large (64GB+)** | ⚠️ Considere manter AMM ou usar Oracle Managed Files |
| **DBaaS (OCI, AWS)** | ✅ Use pra otimizar antes de resize |

## Workflow Típico

```bash
# 1. Validar conectividade
ssh -q oracle@192.168.1.95 "sqlplus -v"

# 2. Executar tuning
./oracle_memory_tuning_26ai.sh -h 192.168.1.95 -u oracle -d orcl

# 3. Revisar relatório
cat ./oracle_tuning_reports/tuning_report_20260808_153227.txt

# 4. Monitorar 24h (via v$sysmetric)
# ssh oracle@192.168.1.95 "sqlplus -s / as sysdba @monitor_pga_24h.sql"

# 5. Ajustar se necessário (ex: PGA muito apertado)
# ssh oracle@192.168.1.95 "sqlplus / as sysdba" << EOF
# ALTER SYSTEM SET PGA_AGGREGATE_TARGET=400M SCOPE=SPFILE;
# SHUTDOWN IMMEDIATE; STARTUP;
# EOF
```

## Troubleshooting

### "SSH connection refused"
```bash
# Testar conectividade
ssh -v oracle@192.168.1.95 "echo connected"

# Se pedir password, configure SSH key auth:
ssh-copy-id -i ~/.ssh/id_rsa.pub oracle@192.168.1.95
```

### "SPFILE: does not exist"
```bash
# O script cria um. Se falhar:
ssh oracle@192.168.1.95 "sqlplus / as sysdba <<< 'CREATE SPFILE FROM PFILE;'"
```

### "ORA-01017: invalid username/password; logon denied"
```bash
# Testar acesso direto
ssh oracle@192.168.1.95 "sqlplus / as sysdba <<< 'select * from v\$version;'"
```

### "PGA_AGGREGATE_TARGET=300M is too tight after 24h"
```bash
# Aumentar dinamicamente (não requer restart)
ssh oracle@192.168.1.95 "sqlplus / as sysdba" << EOF
ALTER SYSTEM SET PGA_AGGREGATE_TARGET=500M SCOPE=SPFILE;
SHUTDOWN IMMEDIATE; STARTUP;
EXIT;
EOF
```

## Próximos Passos Após Execução

1. **Monitorar 24h**: Coletar v$sysmetric para observar consumo real de PGA
2. **Ajustar se necessário**: Se `pga_aggregate_target` estiver muito apertado, aumentar
3. **Repetir em outras instâncias**: Oracle 19c, 21c, etc. — valores mudam ligeiramente
4. **Documentar baseline**: Guardar relatório para auditoria/compliance

## Limitações

- ❌ Não funciona com **older than Oracle 11g** (sem SPFILE)
- ❌ Requer **restart** (indisponibilidade) — não é online
- ❌ Valores hardcoded para **4GB** — ajuste para seu ambiente
- ❌ Assume **Linux Oracle** — adaptações necessárias pra AIX/Solaris

## Contato & Contribuições

- **Issues/Bugs**: Abra uma issue no GitHub
- **Melhorias**: PRs bem-vindos
- **Perguntas**: Comente no LinkedIn [@seu-usuario](linkedin.com/in/seu-usuario)

## Licença

GPL-3.0 — Livre para usar, modificar, redistribuir

---

## Changelog

### v1.1 (2026-08-08)
- ✅ Captura baseline (ANTES) completo
- ✅ Comparação ANTES/DEPOIS no relatório
- ✅ Salva SWAP utilizado pra validação
- ✅ Output colorido melhorado

### v1.0 (2026-08-07)
- Initial release — migração AMM → ASMM automatizada

---

**Desenvolvido por**: [Seu Nome] — DBA/SRE  
**Oracle versions testadas**: 26ai, 19c  
**Linux**: Oracle Linux 7+, CentOS 7+, Ubuntu 20.04+
