---
description: Guia e padrões de implementação de senhas seguras, gerência de segredos, mascaramento de logs e políticas de acesso para ambientes de Homologação e Produção (Oracle Database, Linux e Aplicações).
---

# Skill: Senhas Seguras e Gestão de Segredos (Homologação e Produção)

Esta skill estabelece o padrão obrigatório para criação, armazenagem, uso, mascaramento e rotação de senhas em projetos de banco de dados Oracle, infraestrutura Linux e serviços integrados, cobrindo especificidades dos ambientes de **Homologação (STG)** e **Produção (PRD)**.

---

## 1. Regras Absolutas de Segurança (Padrão do Projeto)

1. **PROIBIDO Hardcode e Exibição de Senhas**:
   - Nunca escrever senhas em texto puro em arquivos de skill, scripts, Playbooks, repositórios Git ou documentações.
   - Nunca exibir senhas em saídas padrão (`stdout`/`stderr`), logs de execução ou relatórios.

2. **Carregamento Seguro via `.env` ou Vault**:
   - Carregar segredos em memória via arquivo `.env` (`.env.homolog`, `.env.prod`) com permissões restritas (`chmod 600`), ou integração com Cofre de Segredos (HashiCorp Vault, Oracle Key Vault, CyberArk, AWS Secrets Manager).
   - O arquivo `.env` e arquivos contendo credenciais de chave/wallet **devem obrigatoriamente** constar no `.gitignore`.

3. **Mascaramento Obrigatório em Logs**:
   - Todo comando ou script que manipula senhas deve tratar e substituir valores sensíveis por `***` nos outputs de console e logs de auditoria.

4. **Autenticação sem Senha na Linha de Comando**:
   - **Proibido** passar senhas via argumentos de linha de comando visíveis ao processo (ex: `sqlplus user/password@db`, `sshpass -p`, `mysql -u root -pPassword`). Tais comandos vazam a credencial na lista de processos do sistema (`ps -ef` / `ps aux`) e no `history`.
   - Utilizar obrigatoriamente:
     - **Oracle**: Autenticação SO (`/ as sysdba`), Oracle Wallet / Secure External Password Store (SEPS) ou passagem por EOF/Stdin.
     - **Linux/SSH**: Autenticação por chave pública/privada (Ed25519 ou RSA 4096-bit com chave em `~/.ssh/` e permissão `600`).

5. **Isolamento Absoluto entre Ambientes**:
   - As senhas, chaves SSH e wallets de **Homologação** jamais podem ser reutilizadas em **Produção**.
   - As contas administrativas (`SYS`, `SYSTEM`, `root`, `oracle`) devem possuir credenciais únicas e independentes por servidor/banco.

---

## 2. Matriz de Políticas: Homologação vs. Produção

| Critério | Homologação (STG / QA) | Produção (PRD) |
|---|---|---|
| **Comprimento Mínimo** | 12 a 16 caracteres | 16 a 32 caracteres (ou passphrase > 24) |
| **Entropia Mínima** | ≥ 60 bits | ≥ 90 bits |
| **Composição** | Maiúsculas, minúsculas, números, especiais | Maiúsculas, minúsculas, números, caracteres especiais complexos |
| **Armazenamento** | `.env.homolog` (permissão `600`) / Vault | Vault / Oracle Key Vault / Wallet Criptografada |
| **Validade / Rotação** | 90 a 180 dias | 30 a 90 dias (ou rotação automática via Vault) |
| **Histórico de Senhas** | Últimas 5 senhas bloqueadas | Últimas 10 senhas bloqueadas |
| **Bloqueio por Tentativa** | 5 tentativas falhas → 15 min lock | 3 tentativas falhas → bloqueio com alerta de SIEM |
| **Acesso Administrativo** | SSH Key / Sudo auditado | SSH Key + Bastion Host / PAM + MFA + Audit Log |

---

## 3. Especificação Técnica de Complexidade de Senhas

### 3.1 — Regras para Ambientes de Homologação (STG)
- **Tamanho**: Mínimo 12 caracteres.
- **Composição Exigida**:
  - Pelo menos 2 letras maiúsculas (`A-Z`).
  - Pelo menos 2 letras minúsculas (`a-z`).
  - Pelo menos 2 números (`0-9`).
  - Pelo menos 1 caractere especial (`#`, `_`, `$`, `%`, `-`).
- **Restrições**:
  - Não conter o nome do usuário, nome do banco (`ORACLE_SID`), hostname ou palavras como `oracle`, `admin`, `123456`, `homolog`, `teste`.

### 3.2 — Regras para Ambientes de Produção (PRD)
- **Tamanho**: Mínimo 16 a 24 caracteres (recomendado 24+ para contas de serviço/DBA).
- **Composição Exigida**:
  - Pelo menos 3 letras maiúsculas (`A-Z`).
  - Pelo menos 3 letras minúsculas (`a-z`).
  - Pelo menos 3 números (`0-9`).
  - Pelo menos 2 caracteres especiais (`#`, `_`, `$`, `%`, `!`, `^`, `&`, `*`, `-`).
- **Restrições Estritas**:
  - Proibido qualquer substring presente no dicionário (Dictionary Attack Protection).
  - Proibido variações simples (ex: `P@ssword123`).
  - Proibida repetição de mais de 2 caracteres idênticos consecutivos (ex: `aaa`, `111`).
  - Não conter ano atual ou nome da empresa/projeto.

---

## 4. Implementação no Oracle Database (Profiles e Password Verification Function)

Para aplicar estas regras no banco Oracle 19c / 23ai:

### 4.1 — Ativação de Profile e Verificação no Oracle

```sql
-- Executar como SYSDBA no CDB$ROOT e em PDBs

-- 1. Habilitar a função de verificação padrão estrita da Oracle
@?/rdbms/admin/catpwd.sql

-- 2. Criar Profile para Homologação (STG_PROFILE)
CREATE PROFILE STG_PROFILE LIMIT
  FAILED_LOGIN_ATTEMPTS 5
  PASSWORD_LIFE_TIME 180
  PASSWORD_REUSE_TIME 365
  PASSWORD_REUSE_MAX 5
  PASSWORD_LOCK_TIME 1/24
  PASSWORD_GRACE_TIME 7
  PASSWORD_VERIFY_FUNCTION ORA12C_STRICT_VERIFY_FUNCTION;

-- 3. Criar Profile para Produção (PRD_PROFILE)
CREATE PROFILE PRD_PROFILE LIMIT
  FAILED_LOGIN_ATTEMPTS 3
  PASSWORD_LIFE_TIME 90
  PASSWORD_REUSE_TIME 730
  PASSWORD_REUSE_MAX 10
  PASSWORD_LOCK_TIME 1
  PASSWORD_GRACE_TIME 3
  PASSWORD_VERIFY_FUNCTION ORA12C_STRONG_VERIFY_FUNCTION;

-- 4. Atribuir ao usuário da aplicação / DBA
ALTER USER app_user PROFILE PRD_PROFILE;
```

---

## 5. Práticas Operacionais Contra Vazamento de Senhas

### 5.1 — Evitando a Exibição de Senhas no Process List (`ps`)

❌ **INCORRETO (Vaza senha em `ps aux` e `~/.bash_history`)**:
```bash
# NUNCA FAÇA ISSO:
sqlplus sys/MinhaSenha123#2026@ORCL as sysdba
```

V **CORRETO (Autenticação SO sem senha em linha de comando)**:
```bash
# Usar OS Authentication local:
sqlplus / as sysdba

# Ou via Here-Doc / Stdin mascarado:
sqlplus -s /nolog <<EOF
connect sys/${ORACLE_PWD}@${ORACLE_SID} as sysdba
SELECT name, open_mode FROM v\$database;
EOF
```

V **CORRETO (Uso de Oracle Secure External Password Store - SEPS / Wallet)**:
```bash
# Conectar sem digitar senha, utilizando wallet criptografada no cliente:
sqlplus /@ORCL_PRD_SYS
```

### 5.2 — Mascaramento de Saída em Shell Scripts

Sempre utilizar filtros `sed`/`awk` ao registrar variáveis sensíveis em logs:

```bash
# Exemplo de função de logging com mascaramento automático:
mask_secret() {
  local input="$1"
  local secret="$2"
  if [ -n "$secret" ]; then
    echo "$input" | sed "s/${secret}/***SECURE_PASSWORD***/g"
  else
    echo "$input"
  fi
}

# Exemplo de execução segura:
RAW_LOG=$(sqlplus -s /nolog <<EOF
connect sys/${ORACLE_PWD}@${ORACLE_SID} as sysdba
ALTER USER scott IDENTIFIED BY "${NEW_PWD}";
EOF
)

# Gravar log mascarado
mask_secret "$RAW_LOG" "$ORACLE_PWD" >> /var/log/oracle_deploy.log
```

---

## 6. Scripts Utilitários para Geração de Senhas Altamente Seguras

### 6.1 — Gerador em Bash (Usando OpenSSL / urandom)

```bash
#!/usr/bin/env bash
# Gerador de Senha Segura de Alta Entropia (Compatível com Oracle/Linux)

generate_secure_password() {
  local length=${1:-24}
  # Garante caracteres maiúsculos, minúsculos, números e especiais permitidos pelo Oracle
  local pass
  pass=$(openssl rand -base64 48 | tr -dc 'A-Za-z0-9#_%' | head -c "$length")
  
  # Garante que começa com letra (requisito para identificadores de senha no Oracle sem aspas)
  local first_char
  first_char=$(openssl rand -base64 12 | tr -dc 'A-Za-z' | head -c 1)
  
  echo "${first_char}${pass:1}"
}

echo "Senha para STG (16 chars): $(generate_secure_password 16)"
echo "Senha para PRD (24 chars): $(generate_secure_password 24)"
```

### 6.2 — Gerador em Python (Criptograficamente Seguro)

```python
#!/usr/bin/env python3
import secrets
import string

def generate_oracle_secure_password(length=24):
    if length < 16:
        raise ValueError("Senhas de produção devem ter no mínimo 16 caracteres.")
        
    alphabet_upper = string.ascii_uppercase
    alphabet_lower = string.ascii_lowercase
    digits = string.digits
    special = "#_$%-"

    # Garante pelo menos 3 de cada classe
    pwd = [
        secrets.choice(alphabet_upper) for _ in range(3)
    ] + [
        secrets.choice(alphabet_lower) for _ in range(3)
    ] + [
        secrets.choice(digits) for _ in range(3)
    ] + [
        secrets.choice(special) for _ in range(2)
    ]

    # Preenche o restante
    all_chars = alphabet_upper + alphabet_lower + digits + special
    pwd += [secrets.choice(all_chars) for _ in range(length - len(pwd))]

    # Embaralha
    secrets.SystemRandom().shuffle(pwd)

    # Garante que o primeiro caractere seja uma letra (padrão Oracle)
    if pwd[0] not in (alphabet_upper + alphabet_lower):
        pwd[0] = secrets.choice(alphabet_upper)

    return "".join(pwd)

if __name__ == "__main__":
    print(f"Senha Gerada para Produção: {generate_oracle_secure_password(24)}")
```

---

## 7. Checklist de Validação e Auditoria

Antes de promover qualquer ambiente para **Homologação** ou **Produção**, valide os seguintes pontos:

- [ ] Arquivo `.env` possui permissão restrita `600` e pertence apenas ao usuário operacional (`oracle`/`app`).
- [ ] O `.env` está explicitamente incluído no `.gitignore`.
- [ ] Nenhuma senha de conta padrão (`SYS`, `SYSTEM`, `SYSTEM/MANAGER`, `DBSNMP`, `OUTLN`) está utilizando a senha default.
- [ ] O Profile `PRD_PROFILE` / `STG_PROFILE` com `PASSWORD_VERIFY_FUNCTION` está associado a todas as contas de usuário do banco.
- [ ] O acesso SSH root/oracle é realizado exclusivamente por chave pública/privada (sem login por senha interativa).
- [ ] Não existem senhas registradas nos históricos de shell (`.bash_history`, `.zsh_history`).
- [ ] Os scripts de deploy realizam o mascaramento de logs com `***`.
- [ ] As credenciais de Homologação são completamente distintas das de Produção.
