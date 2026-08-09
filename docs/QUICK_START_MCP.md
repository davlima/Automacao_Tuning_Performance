# Quick Start — Automação Oracle via VSCode + MCP Claude

## Setup rápido (5 minutos)

### 1. Copiar os arquivos para seu projeto

```bash
cd ~/seu_projeto_oracle
cp oracle_memory_tuning_26ai.sh .
cp PROMPT_Automacao_Oracle_Memory_Tuning.md .
cp README_CLI_Automation.md .
cp EXEMPLO_USO_COMPLETO.sh .

chmod +x *.sh
```

### 2. Configurar SSH sem password (opcional, mas recomendado)

```bash
# Uma única vez
ssh-keygen -t rsa -N "" -f ~/.ssh/id_oracle
cat ~/.ssh/id_oracle.pub | ssh oracle@192.168.1.101 'cat >> ~/.ssh/authorized_keys'
cat ~/.ssh/id_oracle.pub | ssh oracle@192.168.1.100 'cat >> ~/.ssh/authorized_keys'

# Testar
ssh -i ~/.ssh/id_oracle oracle@192.168.1.101 "echo 'OK'"
ssh -i ~/.ssh/id_oracle oracle@192.168.1.100 "echo 'OK'"
```

### 3. Abrir VSCode com pasta do projeto

```bash
code ~/seu_projeto_oracle
```

---

## Fluxo via MCP (usando @claude no VSCode)

### Opção A: Rodar tudo automaticamente

Abra terminal integrado no VSCode (`Ctrl+` `) e digite:

```bash
./EXEMPLO_USO_COMPLETO.sh
```

Pronto. Isso executa:
- Tuning no 26ai
- Tuning no 19c
- Gera relatórios
- Extrai dados pra post

**Tempo total:** ~5-10 minutos

---

### Opção B: Rodar manualmente (mais controle)

#### Passo 1: Tuning no 26ai

```bash
./oracle_memory_tuning_26ai.sh -h 192.168.1.101 -u oracle -d ODB26AI
```

Salva relatório em: `oracle_tuning_reports/tuning_report_*.txt`

#### Passo 2: Tuning no 19c

```bash
./oracle_memory_tuning_26ai.sh -h 192.168.1.100 -u oracle -d ORCL19C
```

#### Passo 3: Ver relatórios

```bash
cat oracle_tuning_reports/tuning_report_*.txt
```

#### Passo 4: Copiar dados para post

```bash
# Extrair dados do 26ai
grep -A 5 "CONFIGURAÇÃO FINAL" oracle_tuning_reports/tuning_report_*.txt | head -10

# Extrair dados do 19c
grep -A 5 "RESULTADO:" oracle_tuning_reports/tuning_report_*.txt | tail -10
```

---

### Opção C: Usar @claude via MCP

Se está dentro do VSCode com MCP configurado, pode chamar Claude diretamente:

```
@claude Execute o lab de tuning:

1. Rode: ./oracle_memory_tuning_26ai.sh -h 192.168.1.101 -u oracle -d ODB26AI
2. Rode: ./oracle_memory_tuning_26ai.sh -h 192.168.1.100 -u oracle -d ORCL19C
3. Mostre o conteúdo dos relatórios em oracle_tuning_reports/
4. Extraia as métricas principais (RAM, swap, parâmetros)
5. Gere um resumo formatado pra post LinkedIn
```

Claude vai:
- Executar os comandos
- Coletar outputs
- Organizar dados
- Gerar resumo pronto pra post

---

## Estrutura de arquivos (após rodar)

```
seu_projeto_oracle/
├── oracle_memory_tuning_26ai.sh          ✓ Script principal
├── PROMPT_Automacao_Oracle_Memory_Tuning.md
├── README_CLI_Automation.md
├── EXEMPLO_USO_COMPLETO.sh
├── QUICK_START_MCP.md                     ← você está aqui
│
├── oracle_tuning_reports/                 ✓ Criado após rodar
│   ├── tuning_report_20260807_192000.txt  (26ai)
│   ├── tuning_report_20260807_193500.txt  (19c)
│   └── comparison_26ai_vs_19c_*.txt       (relatório comparativo)
│
└── linkedin_posts/                        ✓ Criado após rodar
    └── post_data_*.txt                    (dados pra post)
```

---

## Checklist antes de rodar

- [ ] SSH configurado? (`ssh -i ~/.ssh/id_oracle oracle@192.168.1.101 "echo OK"`)
- [ ] Oracle 19c running? (`ps aux | grep smon`)
- [ ] Oracle 26ai running? (na outra VM)
- [ ] `chmod +x *.sh` foi feito?
- [ ] Diretório `oracle_tuning_reports/` vai ser criado automaticamente

---

## Troubleshooting rápido

| Problema | Solução |
|----------|---------|
| `command not found: ./oracle...` | Rodar `chmod +x oracle_memory_tuning_26ai.sh` |
| SSH permission denied | Configurar SSH key (veja Setup rápido #2) |
| ORA-01017 | Testar `ssh oracle@HOST "sqlplus / as sysdba"` |
| Script muito lento | Normal — 1º restart demora. Aguardar. |

---

## Usar outputs no post LinkedIn

Após rodar EXEMPLO_USO_COMPLETO.sh, você tem em `linkedin_posts/post_data_*.txt`:

```
RAM antes 26ai: 1.9G total | 752M used | 670M free
RAM depois 26ai: 1.9G total | 490M used | 560M free

Swap antes 26ai: 2.0G total | 2.0G free
Swap depois 26ai: 2.0G total | 2.0G - 41M free
```

Copiar isso pro texto do post:

```
TL;DR: migrei Oracle 19c/26ai de AMM para ASMM em 4GB VMs.

[Screenshot 1 — ANTES]
RAM: 1.9G | 752M used | 670M free
Swap: praticamente zero

[Screenshot 2 — Implementação]
7x "System altered" — todos os ALTER SYSTEM aplicados

[Screenshot 3 — DEPOIS]
RAM: 1.9G | 490M used | 560M free
Swap: 41M apenas

Ganho: liberamos 180M de RAM pra SO/aplicações,
matamos swap, controle fino de SGA/PGA.

Vocês ainda usam AMM ou migraram pro ASMM?

#Oracle #DBA #SRE #DBRE
```

---

## Próximos labs (usar mesmo template)

Após dominar esse, pode adaptar o script pra:

1. **RMAN backup/recovery** — mesmo template, outros comandos
2. **Data Pump export/import** — mesmo template, outros comandos
3. **Multitenant clone** — mesmo template, criar PDB

Todos vão ter:
- Pré-checks
- Ação principal
- Validação
- Relatório antes/depois

---

## Salvar no GitHub (portfolio)

```bash
cd ~/seu_projeto_oracle

git init
git add .
git commit -m "Lab: Oracle Memory Tuning Automation (AMM→ASMM) via CLI/MCP"
git branch -M main
git remote add origin https://github.com/seu_usuario/oracle_labs.git
git push -u origin main
```

Link pro LinkedIn:
```
Lab prático: Automatizei tuning de memória Oracle 19c/26ai 
usando bash/CLI. Script captura baseline, aplica ASMM, 
gera relatório antes/depois.

Resultado: 560M RAM livre, zero swap, controle fino de SGA/PGA.

Reutilizável em qualquer VM Oracle Linux 4GB.

GitHub: github.com/seu_usuario/oracle_labs
```

---

## Tempo estimado

- **Setup SSH:** 2 min
- **Rodar EXEMPLO_USO_COMPLETO.sh:** 5-10 min
- **Revisar relatórios:** 3 min
- **Integrar dados no post:** 2 min

**Total:** 15 minutos max

---

## Suporte

Se der erro:

1. Rodar com debug: `bash -x oracle_memory_tuning_26ai.sh ...`
2. Testar SSH: `ssh oracle@192.168.1.101 "free -h"`
3. Verificar Oracle: `ssh oracle@192.168.1.101 "sqlplus / as sysdba <<< 'SELECT 1;'"`

---

**Você está 90% pronto. Falta só rodar. Let's go! 🚀**
