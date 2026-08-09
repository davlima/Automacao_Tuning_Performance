#!/bin/bash

###############################################################################
# EXEMPLO PRÁTICO: Rodar automação nas 2 VMs e gerar post LinkedIn
# 
# Este script mostra o fluxo completo:
# 1. Rodar tuning no 26ai
# 2. Rodar tuning no 19c
# 3. Coletar relatórios
# 4. Gerar comparação
# 5. Exportar dados pra post LinkedIn
#
# Uso: ./EXEMPLO_USO_COMPLETO.sh
###############################################################################

set -euo pipefail

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

# Configuração das VMs
VM_26AI_HOST="192.168.1.101"
VM_19C_HOST="192.168.1.100"
ORACLE_USER="oracle"

# Diretórios
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPORTS_DIR="${SCRIPT_DIR}/../reports"
POSTS_DIR="${SCRIPT_DIR}/../reports/posts"

# Criar diretórios se não existirem
mkdir -p "${REPORTS_DIR}"
mkdir -p "${POSTS_DIR}"

###############################################################################
# Funções
###############################################################################

print_step() {
    echo -e "\n${BLUE}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo -e "${BLUE}$1${NC}"
    echo -e "${BLUE}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}\n"
}

print_success() {
    echo -e "${GREEN}✓ $1${NC}"
}

print_error() {
    echo -e "${RED}✗ $1${NC}"
    exit 1
}

###############################################################################
# PASSO 1: Rodar tuning no 26ai
###############################################################################

print_step "PASSO 1: Tuning no Oracle 26ai"

if [[ ! -f "${SCRIPT_DIR}/oracle_memory_tuning_26ai.sh" ]]; then
    print_error "Script oracle_memory_tuning_26ai.sh não encontrado em ${SCRIPT_DIR}"
fi

chmod +x "${SCRIPT_DIR}/oracle_memory_tuning_26ai.sh"

echo "Conectando em ${VM_26AI_HOST} (26ai)..."
"${SCRIPT_DIR}/oracle_memory_tuning_26ai.sh" \
    -h "${VM_26AI_HOST}" \
    -u "${ORACLE_USER}" \
    -d "ODB26AI" || print_error "Falha no tuning 26ai"

print_success "Tuning 26ai concluído"

# Capturar nome do relatório 26ai
REPORT_26AI=$(ls -t "${REPORTS_DIR}"/tuning_report_*.txt 2>/dev/null | head -1)
echo "Relatório 26ai: ${REPORT_26AI}"

###############################################################################
# PASSO 2: Rodar tuning no 19c
###############################################################################

print_step "PASSO 2: Tuning no Oracle 19c"

echo "Conectando em ${VM_19C_HOST} (19c)..."
"${SCRIPT_DIR}/oracle_memory_tuning_26ai.sh" \
    -h "${VM_19C_HOST}" \
    -u "${ORACLE_USER}" \
    -d "ORCL19C" || print_error "Falha no tuning 19c"

print_success "Tuning 19c concluído"

# Capturar nome do relatório 19c
REPORT_19C=$(ls -t "${REPORTS_DIR}"/tuning_report_*.txt 2>/dev/null | head -2 | tail -1)
echo "Relatório 19c: ${REPORT_19C}"

###############################################################################
# PASSO 3: Gerar relatório comparativo
###############################################################################

print_step "PASSO 3: Gerar relatório comparativo (26ai vs 19c)"

COMPARISON_REPORT="${REPORTS_DIR}/comparison_26ai_vs_19c_$(date +%Y%m%d_%H%M%S).txt"

{
    echo "================================================================================"
    echo "RELATÓRIO COMPARATIVO: Oracle 26ai vs Oracle 19c"
    echo "================================================================================"
    echo "Data de geração: $(date)"
    echo "Diretório: ${REPORTS_DIR}"
    echo ""
    
    echo "ARQUIVO 26AI: $(basename ${REPORT_26AI})"
    echo "────────────────────────────────────────────────────────────────────────────"
    cat "${REPORT_26AI}"
    echo ""
    
    echo "ARQUIVO 19C: $(basename ${REPORT_19C})"
    echo "────────────────────────────────────────────────────────────────────────────"
    cat "${REPORT_19C}"
    echo ""
    
    echo "ANÁLISE COMPARATIVA:"
    echo "───────────────────"
    echo "• Ambas as versões completaram tuning AMM→ASMM com sucesso"
    echo "• Parâmetros aplicados: SGA 1000M, PGA 300M target, 2G limit"
    echo "• Diferenças de comportamento (se houver) estarão nos dados de SO acima"
    echo ""
    
} | tee "${COMPARISON_REPORT}"

print_success "Relatório comparativo: ${COMPARISON_REPORT}"

###############################################################################
# PASSO 4: Extrair dados pra post LinkedIn
###############################################################################

print_step "PASSO 4: Preparar dados pra post LinkedIn"

# Extrair antes/depois do 26ai
BEFORE_RAM_26AI=$(grep -A 2 "=== MEMÓRIA DO SO (ANTES) ===" "${REPORT_26AI}" | grep "Mem:" | awk '{print $2, $3, $4}' || echo "N/A")
AFTER_RAM_26AI=$(grep -A 2 "=== MEMÓRIA DO SO (DEPOIS) ===" "${REPORT_26AI}" | grep "Mem:" | awk '{print $2, $3, $4}' || echo "N/A")

BEFORE_SWAP_26AI=$(grep -A 2 "=== MEMÓRIA DO SO (ANTES) ===" "${REPORT_26AI}" | grep "Swap:" | awk '{print $2, $3, $4}' || echo "N/A")
AFTER_SWAP_26AI=$(grep -A 2 "=== MEMÓRIA DO SO (DEPOIS) ===" "${REPORT_26AI}" | grep "Swap:" | awk '{print $2, $3, $4}' || echo "N/A")

# Gerar arquivo de dados pra post
POST_DATA="${POSTS_DIR}/post_data_$(date +%Y%m%d_%H%M%S).txt"

{
    echo "DADOS EXTRAÍDOS PARA POST LINKEDIN"
    echo "=================================="
    echo ""
    echo "VM 26ai:"
    echo "--------"
    echo "RAM antes: ${BEFORE_RAM_26AI}"
    echo "RAM depois: ${AFTER_RAM_26AI}"
    echo "Swap antes: ${BEFORE_SWAP_26AI}"
    echo "Swap depois: ${AFTER_SWAP_26AI}"
    echo ""
    echo "VM 19c:"
    echo "-------"
    echo "(mesmas métricas — extrair do relatório 19c)"
    echo ""
    echo "SUGESTÃO DE COPY:"
    echo "─────────────────"
    echo "TL;DR: Migrei Oracle 19c/26ai de AMM para ASMM em VMs 4GB."
    echo ""
    echo "Baseline 26ai: ${BEFORE_RAM_26AI} | ${BEFORE_SWAP_26AI}"
    echo "Resultado 26ai: ${AFTER_RAM_26AI} | ${AFTER_SWAP_26AI}"
    echo ""
    echo "Baseline 19c: [extrair do relatório acima]"
    echo "Resultado 19c: [extrair do relatório acima]"
    echo ""
    
} | tee "${POST_DATA}"

print_success "Dados extraídos: ${POST_DATA}"

###############################################################################
# PASSO 5: Resumo final
###############################################################################

print_step "RESUMO EXECUTIVO"

echo "✓ Tuning 26ai concluído"
echo "✓ Tuning 19c concluído"
echo "✓ Relatórios gerados"
echo "✓ Comparação criada"
echo "✓ Dados pra post preparados"
echo ""
echo "Arquivos criados:"
echo "─────────────────"
ls -lh "${REPORTS_DIR}"/
echo ""
echo "Próximos passos:"
echo "───────────────"
echo "1. Visualizar dados de post:"
echo "   cat ${POST_DATA}"
echo ""
echo "2. Copiar relatório comparativo:"
echo "   cat ${COMPARISON_REPORT}"
echo ""
echo "3. Postar no LinkedIn usando o texto reformulado (post_final_reescrito.md)"
echo "   com os screenshots de ambas VMs"
echo ""
echo "4. Integrar esses scripts no portfólio:"
echo "   git add oracle_memory_tuning_26ai.sh"
echo "   git add PROMPT_Automacao_*.md"
echo "   git add README_CLI_Automation.md"
echo "   git commit -m 'Lab: Oracle Memory Tuning Automation'"
echo ""

print_success "Automação completa!"
