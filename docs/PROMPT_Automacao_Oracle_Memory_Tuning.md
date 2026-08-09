# Prompt de Automação: Oracle Memory Tuning (AMM → ASMM)

## Meta
Automatizar a migração de AMM para ASMM em instâncias Oracle 19c e 26ai através de CLI com relatório comparativo antes/depois.

---

## Modo de uso (CLI via MCP/VSCode)

### Opção 1: Executar diretamente via bash

```bash
# Na pasta do projeto:
chmod +x oracle_memory_tuning_26ai.sh

# VM 26ai
./oracle_memory_tuning_26ai.sh -h 192.168.1.101 -u oracle -d ODB26AI

# VM 19c (mesmo script, diferentes valores de output)
./oracle_memory_tuning_26ai.sh -h 192.168.1.100 -u oracle -d ORCL19C
```

### Opção 2: Invocar via MCP (VSCode + antigravity)

```
@claude Executa automação de tuning no 26ai:
- Host: 192.168.1.101
- User: oracle
- Database: ODB26AI
- Gera relatório comparativo com baseline

Depois roda mesma automação no 19c pra comparação.
```

---

## Input esperado

| Parâmetro | Tipo | Obrigatório | Exemplo |
|-----------|------|------------|---------|
| HOST | IP/hostname | Sim | 192.168.1.101 |
| USER | username | Sim | oracle |
| DB_NAME | db_name | Sim | ODB26AI ou ORCL19C |
| ORACLE_HOME | path | Não | /u01/app/oracle/product/26.0.0 |

---

## Output esperado

### 1. Estrutura de arquivos gerada

```
./oracle_tuning_reports/
├── tuning_report_20260807_192000.txt    (26ai)
├── tuning_report_20260807_193500.txt    (19c)
└── comparison_26ai_vs_19c.txt           (relatório comparativo)
```

### 2. Conteúdo do relatório por VM

```
RELATÓRIO DE TUNING: Oracle 26ai — AMM → ASMM
═════════════════════════════════════════════
Data: Thu Aug 07 2026 19:20:00 UTC
Host: 192.168.1.101
Database: ODB26AI

CONFIGURAÇÃO FINAL (ASMM):
─────────────────────────
• MEMORY_TARGET: 0 (AMM desativado)
• SGA_MAX_SIZE: 1000M (fixo)
• SGA_TARGET: 1000M
• PGA_AGGREGATE_TARGET: 300M (dinâmico)
• PGA_AGGREGATE_LIMIT: 2G (hard cap)
• PROCESSES: 150

RESULTADO:
─────────
• RAM utilizada: 490M de 1.9G (26%)
• RAM livre: 560M (29%)
• Swap: 41M de 2G (praticamente zero)

[estado pós-restart — parâmetros confirmados]
```

---

## Pré-requisitos

- [ ] SSH access às VMs (sem password, usando key ou expect script)
- [ ] Oracle 19c ou 26ai instalado e running
- [ ] Permissão `sqlplus / as sysdba` ativa
- [ ] bash 4.0+
- [ ] curl ou wget (opcional, pra logging remoto)

---

## Fluxo do script

```
1. Parse de argumentos (host, user, db_name)
2. PRÉ-CHECKS: Capturar baseline (free -h, sysctl, v$parameter)
3. BACKUP: CREATE PFILE FROM SPFILE
4. SPFILE: Garantir SPFILE ativo (criar se necessário)
5. ALTER: Aplicar 6 comandos de tuning ASMM
6. RESTART: SHUTDOWN IMMEDIATE + STARTUP
7. VALIDAÇÃO: Confirmar parâmetros pós-restart
8. RELATÓRIO: Gerar arquivo estruturado antes/depois
```

---

## Casos de uso (Skill)

### Caso 1: Lab em VM isolada (sem automatizar)
```
./oracle_memory_tuning_26ai.sh -h localhost -u oracle -d ODB26AI
```

### Caso 2: Automação em homolog (gerar evidência antes/depois)
```
./oracle_memory_tuning_26ai.sh -h 192.168.1.101 -u oracle -d ODB26AI \
  && echo "Tuning 26ai completo" \
  && ./oracle_memory_tuning_26ai.sh -h 192.168.1.100 -u oracle -d ORCL19C \
  && echo "Tuning 19c completo"
```

### Caso 3: Portfólio (documentar labs para LinkedIn/GitHub)
```
./oracle_memory_tuning_26ai.sh -h <vm> -u oracle -d <db> \
  && ls -lh ./oracle_tuning_reports/ \
  && cat ./oracle_tuning_reports/tuning_report_*.txt
```

---

## Tratamento de erros

| Erro | Causa | Solução |
|------|-------|---------|
| `SSH: Permission denied` | Key não configurada | Adicionar pub key em ~/.ssh/authorized_keys na VM |
| `ORA-01017: invalid username/password` | SQLPlus sem permissão | Confirmar que `/as sysdba` tá funcionando localmente |
| `ORA-00093: PGA constraint` | 26ai pode ter constraint diferente | Script testa pra 2048M (safe pra ambas), ajustar se necessário |
| `MEMORY_TARGET not accepted` | /dev/shm menor que esperado | Script zera antes, should work; se não, aumentar /dev/shm |

---

## Customizações por versão

### Oracle 19c
```bash
# Constraint: PGA_AGGREGATE_LIMIT ≥ 2048M é obrigatório
# Script usa 2048M — OK
# MEMORY_TARGET: Pode ficar em 0 sem problema
```

### Oracle 26ai
```bash
# Constraint: Similar ao 19c (valida 2048M)
# PGA_AGGREGATE_LIMIT: 2G é seguro, pode ir até 4G se RAM permitir
# MEMORY_TARGET: Deve ser 0 pra ASMM puro
```

---

## Saída esperada no terminal

```
=== Oracle Memory Tuning — AMM → ASMM (26ai) ===

Host: 192.168.1.101
User: oracle
Database: ODB26AI
Relatório: ./oracle_tuning_reports/tuning_report_20260807_192000.txt

=== PASSO 1: PRÉ-CHECKS (BASELINE) ===

Conectando em 192.168.1.101 para coleta de baseline...
✓ Pré-checks completados

=== PASSO 2: BACKUP DO PFILE ===

✓ PFILE de backup criado em /tmp/init_pre_memory_change_26ai.ora

=== PASSO 3: GARANTIR SPFILE ATIVO ===

✓ SPFILE ativo e pronto

=== PASSO 4: APLICAR TUNING ASMM ===

✓ Parâmetros ASMM aplicados ao SPFILE

=== PASSO 5: SHUTDOWN/STARTUP ===

✓ Instância reiniciada com novos parâmetros

=== PASSO 6: VALIDAÇÃO (PÓS-RESTART) ===

=== PARÂMETROS ORACLE (DEPOIS) ===
memory_target                        0
pga_aggregate_limit                  2048
pga_aggregate_target                 300
processes                            150
sga_max_size                         1000
sga_target                           1000

=== MEMÓRIA DO SO (DEPOIS) ===
              total        used        free      shared  buff/cache   available
Mem:          1.9Gi       490Mi       560Mi       24Mi       523Mi       670Mi
Swap:         2.0Gi        41Mi       2.0Gi

=== RESUMO EXECUTIVO ===

✓ Baseline capturado (estado AMM original)
✓ PFILE de backup criado
✓ SPFILE ativado
✓ Parâmetros ASMM aplicados
✓ Instância reiniciada
✓ Validação completada
✓ Relatório gerado

Arquivo de saída: ./oracle_tuning_reports/tuning_report_20260807_192000.txt

✓ Script concluído sem erros
```

---

## Próximas automações (roadmap)

- [ ] Gerar relatório comparativo 19c vs 26ai automaticamente
- [ ] Stress test com swingbench pós-tuning
- [ ] Monitorar v$sysmetric por 1h e plotar consumo de PGA
- [ ] Backup de SPFILEs pré/pós tuning pra GitHub/GitLab
- [ ] Integrar com monitoring (Prometheus, DataGrip alerts)

---

## Invocação via MCP (exemplo completo)

Se estiver usando MCP no VSCode com antigravity terminal:

```
@claude Execute a automação de tuning:

Script: ./oracle_memory_tuning_26ai.sh
Parâmetros: -h 192.168.1.101 -u oracle -d ODB26AI

Depois me mostre o relatório final em ./oracle_tuning_reports/
e faça upload pra /mnt/user-data/outputs/ pra eu integrar no post.
```

---

## Documentação para portfólio

```markdown
# Lab: Automação de Oracle Memory Tuning (CLI)

**Descrição:** Script bash que automatiza migração de AMM para ASMM 
em Oracle 19c/26ai com relatório estruturado antes/depois.

**Tecnologias:** Bash, SSH, SQLPlus, Oracle 19c/26ai, Linux

**Resultado:** Tuning 4GB VM de 792M (AMM) → 1000M SGA + 300M PGA (ASMM)

**Saída:** Relatório comparativo, métricas de SO, parâmetros validados

**Lições aprendidas:**
- Constraint de versão (19c: PGA_AGGREGATE_LIMIT ≥ 2048M)
- PFILE vs SPFILE em recovery scenarios
- Alocação granular em ambiente restrito

**GitHub:** [link quando compartilhar]
```

---

## Troubleshooting

**P: Posso rodar isso em produção?**
R: **Não diretamente.** Adicione `--dry-run` mode (simular sem SHUTDOWN) antes de usar em prod. Script current é seguro pro lab/homolog.

**P: E se der ORA-00851 de novo?**
R: Script cria PFILE de backup. Se falhar, recupera automaticamente com:
```bash
ssh oracle@$HOST sqlplus / as sysdba << 'EOF'
STARTUP PFILE='/tmp/init_pre_memory_change_26ai.ora';
EOF
```

**P: Posso customizar SGA_TARGET e PGA_AGGREGATE_TARGET?**
R: Sim, edita linha 200~ do script (hardcoded pra 1000M e 300M). Converte em `--sga` e `--pga` flags se quiser reutilizar.
