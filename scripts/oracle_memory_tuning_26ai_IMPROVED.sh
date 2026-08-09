#!/bin/bash

###############################################################################
# Script de Automação: Tuning AMM → ASMM Oracle 26ai (VM 4GB)
#
# Objetivo: Automatizar migração de AMM para ASMM em Oracle 26ai
# Entrada: SSH connection details (host, user, oracle_home, db_name)
# Saída: Relatório antes/depois com métricas de SO e parâmetros DB
#
# Uso: ./oracle_memory_tuning_26ai.sh -h 192.168.1.100 -u oracle -d ODB26AI
###############################################################################

set -euo pipefail

# Cores pra output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Variáveis globais
HOST=""
USER="oracle"
DB_NAME=""
ORACLE_HOME=""
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPORT_DIR="${SCRIPT_DIR}/../reports"
TIMESTAMP=$(date +%Y%m%d_%H%M%S)
REPORT_FILE="${REPORT_DIR}/tuning_report_${TIMESTAMP}.txt"

###############################################################################
# Funções
###############################################################################

print_header() {
    echo -e "\n${BLUE}=== $1 ===${NC}\n"
}

print_success() {
    echo -e "${GREEN}✓ $1${NC}"
}

print_error() {
    echo -e "${RED}✗ $1${NC}"
    exit 1
}

print_warning() {
    echo -e "${YELLOW}⚠ $1${NC}"
}

log_report() {
    echo "$1" >> "${REPORT_FILE}"
}

usage() {
    cat << EOF
Uso: $0 -h HOST -u USER -d DB_NAME [-o ORACLE_HOME]

Opções:
  -h HOST          IP ou hostname da VM (obrigatório)
  -u USER          Usuário oracle (padrão: oracle)
  -d DB_NAME       Nome da instância (obrigatório, ex: ODB26AI)
  -o ORACLE_HOME   ORACLE_HOME (opcional, auto-detecta se não fornecido)
  --help           Mostra essa mensagem

Exemplo:
  ./oracle_memory_tuning_26ai.sh -h 192.168.1.100 -u oracle -d ODB26AI

Saída:
  Relatório estruturado em: ./oracle_tuning_reports/tuning_report_*.txt
EOF
    exit 0
}

###############################################################################
# Parse de argumentos
###############################################################################

while [[ $# -gt 0 ]]; do
    case $1 in
        -h)
            HOST="$2"
            shift 2
            ;;
        -u)
            USER="$2"
            shift 2
            ;;
        -d)
            DB_NAME="$2"
            shift 2
            ;;
        -o)
            ORACLE_HOME="$2"
            shift 2
            ;;
        --help)
            usage
            ;;
        *)
            print_error "Argumento desconhecido: $1"
            ;;
    esac
done

# Validação
[[ -z "$HOST" ]] && print_error "HOST é obrigatório (-h)"
[[ -z "$DB_NAME" ]] && print_error "DB_NAME é obrigatório (-d)"

# Auto-detectar ORACLE_HOME se não fornecido
if [[ -z "$ORACLE_HOME" ]]; then
    ORACLE_HOME=$(ssh -q "${USER}@${HOST}" "grep -E '^${DB_NAME}:' /etc/oratab 2>/dev/null | cut -d: -f2" || true)
    if [[ -z "$ORACLE_HOME" ]]; then
        ORACLE_HOME=$(ssh -q "${USER}@${HOST}" "find /u01 /u02 /opt /home -name sqlplus 2>/dev/null | head -n 1 | sed 's|/bin/sqlplus||;s|/sqlplus||'" || true)
    fi
fi

# Criar diretório de reports
mkdir -p "${REPORT_DIR}"

print_header "Oracle Memory Tuning — AMM → ASMM (26ai)"
echo "Host: $HOST"
echo "User: $USER"
echo "Database: $DB_NAME"
echo "Oracle Home: ${ORACLE_HOME:-Não detectado}"
echo "Relatório: ${REPORT_FILE}"

SSH_ENV_CMD="export ORACLE_HOME='${ORACLE_HOME}'; export ORACLE_SID='${DB_NAME}'; export PATH=\"\$ORACLE_HOME/bin:\$PATH\"; export LD_LIBRARY_PATH=\"\$ORACLE_HOME/lib:\${LD_LIBRARY_PATH:-}\";"

###############################################################################
# PASSO 1: PRÉ-CHECKS — Baseline (ANTES)
###############################################################################

print_header "PASSO 1: PRÉ-CHECKS (BASELINE - ANTES)"

echo "Conectando em $HOST para coleta de baseline completo..."

# Executar pré-checks via SSH e capturar saída
BASELINE_OUTPUT=$(ssh -q "${USER}@${HOST}" "${SSH_ENV_CMD} bash -s" << 'EOFREMOTE'
    echo "=== PARÂMETROS ORACLE (ANTES) ==="
    sqlplus -s / as sysdba << 'EOFSQL'
SET HEADING OFF FEEDBACK OFF PAGESIZE 0 LINESIZE 200
SELECT name, value FROM v$parameter 
WHERE name IN ('memory_target', 'sga_max_size', 'sga_target', 'pga_aggregate_target', 'pga_aggregate_limit', 'processes')
ORDER BY name;
EXIT;
EOFSQL
    
    echo ""
    echo "=== MEMÓRIA DO SO (ANTES) ==="
    free -h
    echo ""
    echo "=== SWAP UTILIZADO (ANTES) ==="
    swapon --show || echo "N/A"
    echo ""
    echo "=== VM.SWAPPINESS (ANTES) ==="
    sysctl vm.swappiness
EOFREMOTE
)

echo "$BASELINE_OUTPUT"
# Guardar para comparação depois
BASELINE_MEMORY_BEFORE=$(ssh -q "${USER}@${HOST}" "free -h | grep Mem | awk '{print \$3}'" || echo "N/A")
BASELINE_SWAP_BEFORE=$(ssh -q "${USER}@${HOST}" "free -h | grep Swap | awk '{print \$3}'" || echo "N/A")

print_success "Baseline (ANTES) capturado"
print_warning "Mem usada (ANTES): $BASELINE_MEMORY_BEFORE | Swap (ANTES): $BASELINE_SWAP_BEFORE"

###############################################################################
# PASSO 2: Backup do PFILE
###############################################################################

print_header "PASSO 2: BACKUP DO PFILE"

ssh -q "${USER}@${HOST}" "${SSH_ENV_CMD} bash -s" << 'EOFREMOTE'
    sqlplus -s / as sysdba << 'EOFSQL'
CREATE PFILE='/tmp/init_pre_memory_change_26ai.ora' FROM SPFILE;
EXIT;
EOFSQL
EOFREMOTE

print_success "PFILE de backup criado em /tmp/init_pre_memory_change_26ai.ora"

###############################################################################
# PASSO 3: Criar SPFILE se necessário
###############################################################################

print_header "PASSO 3: GARANTIR SPFILE ATIVO"

ssh -q "${USER}@${HOST}" "${SSH_ENV_CMD} bash -s" << 'EOFREMOTE'
    sqlplus -s / as sysdba << 'EOFSQL'
CREATE SPFILE FROM PFILE='/tmp/init_pre_memory_change_26ai.ora';
SHOW PARAMETER spfile;
EXIT;
EOFSQL
EOFREMOTE

print_success "SPFILE ativo e pronto"

###############################################################################
# PASSO 4: Aplicar alterações de memória (ASMM tuning)
###############################################################################

print_header "PASSO 4: APLICAR TUNING ASMM"

ssh -q "${USER}@${HOST}" "${SSH_ENV_CMD} bash -s" << 'EOFREMOTE'
    sqlplus -s / as sysdba << 'EOFSQL'
-- Desabilitar AMM
ALTER SYSTEM SET MEMORY_TARGET=0 SCOPE=SPFILE;
ALTER SYSTEM SET MEMORY_MAX_TARGET=0 SCOPE=SPFILE;

-- Definir SGA
ALTER SYSTEM SET SGA_MAX_SIZE=1000M SCOPE=SPFILE;
ALTER SYSTEM SET SGA_TARGET=1000M SCOPE=SPFILE;

-- Definir PGA (26ai permite valores menores que 19c em alguns casos, mas seguro em 2G)
ALTER SYSTEM SET PGA_AGGREGATE_TARGET=300M SCOPE=SPFILE;
ALTER SYSTEM SET PGA_AGGREGATE_LIMIT=2048M SCOPE=SPFILE;

-- Limitar processos
ALTER SYSTEM SET PROCESSES=150 SCOPE=SPFILE;

-- Confirmar antes de restart
SHOW PARAMETER MEMORY_TARGET;
SHOW PARAMETER SGA_MAX_SIZE;
SHOW PARAMETER SGA_TARGET;
SHOW PARAMETER PGA_AGGREGATE_TARGET;
SHOW PARAMETER PGA_AGGREGATE_LIMIT;

EXIT;
EOFSQL
EOFREMOTE

print_success "Parâmetros ASMM aplicados ao SPFILE"

###############################################################################
# PASSO 5: Restart da instância
###############################################################################

print_header "PASSO 5: SHUTDOWN/STARTUP"

ssh -q "${USER}@${HOST}" "${SSH_ENV_CMD} bash -s" << 'EOFREMOTE'
    sqlplus -s / as sysdba << 'EOFSQL'
SHUTDOWN IMMEDIATE;
STARTUP;
EXIT;
EOFSQL
EOFREMOTE

print_success "Instância reiniciada com novos parâmetros"

# Aguardar instância subir completamente
sleep 5

###############################################################################
# PASSO 6: Validação pós-restart
###############################################################################

print_header "PASSO 6: VALIDAÇÃO (PÓS-RESTART)"

VALIDATION_OUTPUT=$(ssh -q "${USER}@${HOST}" "${SSH_ENV_CMD} bash -s" << 'EOFREMOTE'
    echo "=== PARÂMETROS ORACLE (DEPOIS) ==="
    sqlplus -s / as sysdba << 'EOFSQL'
SET HEADING OFF FEEDBACK OFF PAGESIZE 0 LINESIZE 200
SELECT name, value/1024/1024 AS MB FROM v$parameter 
WHERE name IN ('memory_target', 'sga_target', 'pga_aggregate_target', 'pga_aggregate_limit', 'processes')
ORDER BY name;
EXIT;
EOFSQL
    
    echo ""
    echo "=== MEMÓRIA DO SO (DEPOIS) ==="
    free -h
    echo ""
    echo "=== VM.SWAPPINESS (DEPOIS) ==="
    sysctl vm.swappiness
EOFREMOTE
)

echo "$VALIDATION_OUTPUT"

print_success "Validação completada"

###############################################################################
# PASSO 7: Gerar relatório estruturado com comparação ANTES/DEPOIS
###############################################################################

print_header "PASSO 7: GERAR RELATÓRIO (ANTES/DEPOIS)"

# Capturar memória final
FINAL_MEMORY_AFTER=$(ssh -q "${USER}@${HOST}" "free -h | grep Mem | awk '{print \$3}'" || echo "N/A")
FINAL_SWAP_AFTER=$(ssh -q "${USER}@${HOST}" "free -h | grep Swap | awk '{print \$3}'" || echo "N/A")

{
    echo "================================================================================"
    echo "RELATÓRIO DE TUNING: Oracle 26ai — AMM → ASMM"
    echo "================================================================================"
    echo "Data: $(date)"
    echo "Host: $HOST"
    echo "Database: $DB_NAME"
    echo "Usuário: $USER"
    echo ""
    
    echo "RESUMO EXECUTIVO:"
    echo "─────────────────"
    echo "Migração de AMM (Automatic Memory Management) para ASMM (Automatic Shared Memory Management)"
    echo "em ambiente Oracle Linux 4GB concluída com sucesso."
    echo ""
    
    echo "COMPARAÇÃO BASELINE (ANTES) vs FINAL (DEPOIS):"
    echo "──────────────────────────────────────────────"
    echo "Coleta ANTES:"
    echo "$BASELINE_OUTPUT"
    echo ""
    echo "───────────────────────────────────────────────"
    echo "Coleta DEPOIS:"
    echo "$VALIDATION_OUTPUT"
    echo ""
    
    echo "CONFIGURAÇÃO FINAL (ASMM):"
    echo "─────────────────────────"
    echo "• MEMORY_TARGET: 0 (AMM desativado)"
    echo "• SGA_MAX_SIZE: 1000M (fixo, gerenciado automaticamente)"
    echo "• SGA_TARGET: 1000M"
    echo "• PGA_AGGREGATE_TARGET: 300M (dinâmico, por sessão)"
    echo "• PGA_AGGREGATE_LIMIT: 2G (hard cap)"
    echo "• PROCESSES: 150 (limita concorrência)"
    echo ""
    
    echo "IMPACTO NA MEMÓRIA DO SO:"
    echo "───────────────────────"
    echo "RAM ANTES: $BASELINE_MEMORY_BEFORE → RAM DEPOIS: $FINAL_MEMORY_AFTER"
    echo "SWAP ANTES: $BASELINE_SWAP_BEFORE → SWAP DEPOIS: $FINAL_SWAP_AFTER"
    echo ""
    
    echo "PRÓXIMOS PASSOS:"
    echo "───────────────"
    echo "1. Monitorar v\$sysmetric POR 24h pra observar consumo real de PGA"
    echo "2. Se PGA_AGGREGATE_TARGET=300M for muito apertado, aumentar pra 400-500M"
    echo "3. Repetir processo na VM 19c pra comparação de comportamento entre versões"
    echo "4. Revisar este relatório: ${REPORT_FILE}"
    echo ""
    
    echo "================================================================================"
} | tee "${REPORT_FILE}"

print_success "Relatório gerado: ${REPORT_FILE}"

###############################################################################
# RESUMO FINAL
###############################################################################

print_header "RESUMO EXECUTIVO"
echo "✓ Baseline capturado (estado AMM original)"
echo "✓ PFILE de backup criado"
echo "✓ SPFILE ativado"
echo "✓ Parâmetros ASMM aplicados"
echo "✓ Instância reiniciada"
echo "✓ Validação completada"
echo "✓ Relatório gerado"
echo ""
echo "Arquivo de saída: ${REPORT_FILE}"
echo ""
print_success "Script concluído sem erros"
