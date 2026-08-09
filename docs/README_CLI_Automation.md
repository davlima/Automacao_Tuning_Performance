# Oracle Memory Tuning — Automação via CLI/MCP

## Visão geral

Script bash que automatiza a migração de **AMM → ASMM** em Oracle 19c/26ai com captura de baseline antes/depois e geração de relatório estruturado.

**Use cases:**
- Lab educacional (você faz agora nas 2 VMs)
- Homologação (validar tuning antes de prod)
- Documentação de portfólio (GitHub, LinkedIn posts)
- Comparação 19c vs 26ai (mesmo script, outputs diferentes)

---

## Arquivos inclusos

```
.
├── oracle_memory_tuning_26ai.sh          (script bash principal)
├── PROMPT_Automacao_Oracle_Memory_Tuning.md (spec do prompt/skill)
└── README_CLI_Automation.md              (esse arquivo)
```

---

## Pré-requisitos

```bash
# Local (sua máquina host)
- bash 4.0+
- ssh client
- curl (opcional, pra logging)

# Remoto (VMs Oracle)
- Oracle 19c ou 26ai rodando
- SSH access (com key ou password)
- sqlplus / as sysdba funcionando
- Linux (Oracle Linux, CentOS, Ubuntu)
```

### Setup de SSH sem password (recomendado)

```bash
# Na sua máquina host
ssh-keygen -t rsa -N "" -f ~/.ssh/id_rsa_oracle

# Copiar pub key pra VM
cat ~/.ssh/id_rsa_oracle.pub | ssh oracle@192.168.1.101 'cat >> ~/.ssh/authorized_keys'

# Testar
ssh -i ~/.ssh/id_rsa_oracle oracle@192.168.1.101 "echo 'OK'"
```

---

## Uso rápido

### 1️⃣ Caso simples: rodar em uma VM

```bash
# Chmod pra executar
chmod +x oracle_memory_tuning_26ai.sh

# Rodar no 26ai
./oracle_memory_tuning_26ai.sh \
  -h 192.168.1.101 \
  -u oracle \
  -d ODB26AI

# Output: relatório em ./oracle_tuning_reports/tuning_report_*.txt
```

### 2️⃣ Caso lab completo: rodar em ambas VMs e comparar

```bash
#!/bin/bash
# run_both_vms.sh

SCRIPT="./oracle_memory_tuning_26ai.sh"

echo "=== Tuning VM 26ai ==="
$SCRIPT -h 192.168.1.101 -u oracle -d ODB26AI

echo ""
echo "=== Tuning VM 19c ==="
$SCRIPT -h 192.168.1.100 -u oracle -d ORCL19C

echo ""
echo "=== Relatórios gerados ==="
ls -lh ./oracle_tuning_reports/

echo ""
echo "=== Conteúdo dos relatórios ==="
cat ./oracle_tuning_reports/tuning_report_*.txt
```

Rodar:
```bash
chmod +x run_both_vms.sh
./run_both_vms.sh
```

### 3️⃣ Caso integrado com MCP (VSCode + antigravity)

No VSCode, abra terminal integrado e digite:

```bash
/path/to/oracle_memory_tuning_26ai.sh -h 192.168.1.101 -u oracle -d ODB26AI
```

Ou use @claude para invocar:

```
@claude Execute a automação de tuning no 26ai:

./oracle_memory_tuning_26ai.sh -h 192.168.1.101 -u oracle -d ODB26AI

Depois gere um relatório comparativo com a VM 19c.
```

---

## Fluxo de execução (o que o script faz)

```
INÍCIO
 ├─ Parse de argumentos (-h HOST, -u USER, -d DB_NAME)
 ├─ Validação de input
 ├─ Criar diretório ./oracle_tuning_reports/
 │
 ├─ [PASSO 1] PRÉ-CHECKS
 │  ├─ SSH conecta na VM
 │  ├─ Roda: free -h (memória SO)
 │  ├─ Roda: sysctl vm.swappiness
 │  ├─ Roda: SHOW PARAMETER (v$parameter)
 │  └─ Armazena estado de baseline
 │
 ├─ [PASSO 2] BACKUP DO PFILE
 │  └─ CREATE PFILE FROM SPFILE (plano B)
 │
 ├─ [PASSO 3] GARANTIR SPFILE ATIVO
 │  └─ CREATE SPFILE FROM PFILE (se necessário)
 │
 ├─ [PASSO 4] APLICAR TUNING ASMM
 │  ├─ ALTER SYSTEM SET MEMORY_TARGET=0
 │  ├─ ALTER SYSTEM SET SGA_MAX_SIZE=1000M
 │  ├─ ALTER SYSTEM SET SGA_TARGET=1000M
 │  ├─ ALTER SYSTEM SET PGA_AGGREGATE_TARGET=300M
 │  ├─ ALTER SYSTEM SET PGA_AGGREGATE_LIMIT=2048M
 │  └─ ALTER SYSTEM SET PROCESSES=150
 │
 ├─ [PASSO 5] RESTART
 │  ├─ SHUTDOWN IMMEDIATE
 │  ├─ STARTUP
 │  └─ Aguardar 5s (instância estabilizar)
 │
 ├─ [PASSO 6] VALIDAÇÃO PÓS-RESTART
 │  ├─ Confirmar parâmetros carregados
 │  ├─ Validar free -h (RAM livre)
 │  └─ Validar swap
 │
 ├─ [PASSO 7] GERAR RELATÓRIO
 │  ├─ Antes/depois lado a lado
 │  ├─ Métricas de SO e Oracle
 │  └─ Próximos passos recomendados
 │
 └─ FIM (sucesso)
```

---

## Output esperado

### No terminal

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

... [passos 3-6 com ✓ na frente] ...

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

### Arquivo de relatório

```
================================================================================
RELATÓRIO DE TUNING: Oracle 26ai — AMM → ASMM
================================================================================
Data: Thu Aug 07 2026 19:20:00 UTC
Host: 192.168.1.101
Database: ODB26AI
Usuário: oracle

RESUMO EXECUTIVO:
─────────────────
Migração de AMM (Automatic Memory Management) para ASMM (Automatic Shared 
Memory Management) em ambiente Oracle Linux 4GB concluída com sucesso.

CONFIGURAÇÃO FINAL (ASMM):
─────────────────────────
• MEMORY_TARGET: 0 (AMM desativado)
• SGA_MAX_SIZE: 1000M (fixo, gerenciado automaticamente)
• SGA_TARGET: 1000M
• PGA_AGGREGATE_TARGET: 300M (dinâmico, por sessão)
• PGA_AGGREGATE_LIMIT: 2G (hard cap)
• PROCESSES: 150 (limita concorrência)

RESULTADO ESPERADO:
──────────────────
• RAM utilizada: ~26-30% de 1.9G disponível (~490-570M)
• RAM livre: ~560M+ (margem para OS e aplicações)
• Swap: praticamente zero (<50M de 2G)

[dados de validação real colhidos da VM]

PARÂMETROS ORACLE (DEPOIS):
────────────────────────────
memory_target           0
pga_aggregate_limit     2048
pga_aggregate_target    300
processes               150
sga_max_size            1000
sga_target              1000

MEMÓRIA DO SO (DEPOIS):
──────────────────────
              total        used        free      shared  buff/cache   available
Mem:          1.9Gi       490Mi       560Mi       24Mi       523Mi       670Mi
Swap:         2.0Gi        41Mi       2.0Gi

PRÓXIMOS PASSOS:
───────────────
1. Monitorar v$sysmetric POR 24h pra observar consumo real de PGA
2. Se PGA_AGGREGATE_TARGET=300M for muito apertado, aumentar pra 400-500M
3. Repetir processo na VM 19c pra comparação de comportamento entre versões

================================================================================
```

---

## Tratamento de erros comuns

### Erro: `SSH: Permission denied`

```bash
# Causa: SSH key não configurada

# Solução:
ssh-keygen -t rsa -N "" -f ~/.ssh/id_rsa_oracle
cat ~/.ssh/id_rsa_oracle.pub | ssh oracle@192.168.1.101 'cat >> ~/.ssh/authorized_keys'

# Testar
ssh -i ~/.ssh/id_rsa_oracle oracle@192.168.1.101 "echo 'OK'"
```

### Erro: `ORA-01017: invalid username/password`

```bash
# Causa: sqlplus / as sysdba não está funcionando na VM

# Solução (na VM, como oracle user):
sqlplus / as sysdba
# Deve conectar sem pedir senha

# Se não funcionar, verificar:
su - oracle
. .profile  # carregar variáveis Oracle
sqlplus / as sysdba
```

### Erro: `ORA-00093: PGA_AGGREGATE_LIMIT must be between 2048M and 10000G`

```bash
# Causa: Constraint de versão — valor fora do range

# O script já usa 2048M (safe), mas se customizou:
# Editar linha do script que seta PGA_AGGREGATE_LIMIT
# Usar mínimo 2048M pra 19c/26ai
```

### Erro: `ORA-00851: SGA_MAX_SIZE cannot be set to more than MEMORY_MAX_TARGET`

```bash
# Causa: MEMORY_MAX_TARGET ainda está ativo (AMM não foi desativado)

# O script já zera MEMORY_TARGET e MEMORY_MAX_TARGET antes,
# mas se der mesmo assim:
# - Conectar: sqlplus / as sysdba
# - Rodar: ALTER SYSTEM SET MEMORY_MAX_TARGET=0 SCOPE=SPFILE;
# - SHUTDOWN/STARTUP
```

---

## Customizações

### Alterar SGA_TARGET

Edit line ~200 do script:

```bash
# Procurar:
ALTER SYSTEM SET SGA_MAX_SIZE=1000M SCOPE=SPFILE;

# Trocar pra (ex: 1500M):
ALTER SYSTEM SET SGA_MAX_SIZE=1500M SCOPE=SPFILE;
ALTER SYSTEM SET SGA_TARGET=1500M SCOPE=SPFILE;
```

### Alterar PGA_AGGREGATE_TARGET

```bash
# Procurar:
ALTER SYSTEM SET PGA_AGGREGATE_TARGET=300M SCOPE=SPFILE;

# Trocar pra (ex: 500M):
ALTER SYSTEM SET PGA_AGGREGATE_TARGET=500M SCOPE=SPFILE;
```

### Adicionar dry-run mode

```bash
# No início do script, adicionar flag:
DRY_RUN=${DRY_RUN:-0}

# Depois, envolver as seções críticas:
if [[ $DRY_RUN -eq 1 ]]; then
    echo "[DRY-RUN] Seria executado: SHUTDOWN/STARTUP"
else
    # Executar real
fi
```

Usar: `DRY_RUN=1 ./oracle_memory_tuning_26ai.sh ...`

---

## Integração com portfólio/GitHub

Após rodar, você tem:

1. **Script reutilizável** (`oracle_memory_tuning_26ai.sh`)
2. **Documentação clara** (PROMPT_Automacao_Oracle_Memory_Tuning.md)
3. **Relatórios reais** (./oracle_tuning_reports/tuning_report_*.txt)

Salvar tudo no GitHub:

```bash
git init
git add oracle_memory_tuning_26ai.sh PROMPT_*.md README_*.md oracle_tuning_reports/
git commit -m "Lab: Oracle Memory Tuning Automation (AMM→ASMM)"
git push origin main
```

Link pra LinkedIn:
```
Lab: Automatizei tuning de memória Oracle 19c/26ai com bash. 
Script captura baseline, aplica ASMM, gera relatório antes/depois. 
SGA 1000M, PGA 300M, 560M RAM livre em 4GB.

GitHub: [link]
```

---

## Próximas expansões (roadmap)

- [ ] `--dry-run` mode (simular sem restart)
- [ ] `--sga` e `--pga` flags customizáveis (não hardcoded)
- [ ] Gerar relatório comparativo 19c vs 26ai automaticamente
- [ ] Integrar com Prometheus pra monitorar v$sysmetric pós-tuning
- [ ] Adicionar rollback automático se tuning falhar

---

## Suporte

Se der erro que não está listado:

1. Rodar com `bash -x` pra debug:
   ```bash
   bash -x oracle_memory_tuning_26ai.sh -h 192.168.1.101 -u oracle -d ODB26AI
   ```

2. Verificar SSH manualmente:
   ```bash
   ssh oracle@192.168.1.101 "sqlplus / as sysdba <<< 'SELECT 1 FROM dual; EXIT;'"
   ```

3. Confirmar parâmetros antes de rodar:
   ```bash
   ssh oracle@192.168.1.101 "free -h && sysctl vm.swappiness"
   ```

---

**Pronto pra usar. Sucesso com o lab! 🚀**
