#!/usr/bin/env bash

# Check if any log files exist
if ls *.log >/dev/null 2>&1; then
    # Delete existing log files
    rm -f *.log
    echo "🗑️ Arquivos de log anteriores excluídos."
fi

# Making environment non-interactive
export DEBIAN_FRONTEND=noninteractive

# Check if the argument is 'rerun'
if [ "$1" != "rerun" ]; then
    if type apt >/dev/null 2>&1; then
        # Update package lists and install required packages without confirmation
        sudo apt update -y
        sudo apt install python3-venv -y
    fi
    python3 -m venv .venv
fi

source .venv/bin/activate

# Upgrade pip and install necessary packages
if [ "$1" != "rerun" ]; then
    pip install --upgrade pip
    pip install wheel setuptools
    pip install -r requirements.txt
fi

# Function to send Discord message
send_discord_message() {
    curl -H "Content-Type: application/json" -X POST -d "{\"content\":\"$1\"}" $DISCORD_WEBHOOK
}

# Function to send Telegram message
send_telegram_message() {
    curl -s -X POST "https://api.telegram.org/bot$TELEGRAM_TOKEN/sendMessage" \
         -d chat_id="$TELEGRAM_USER_ID" \
         -d text="$1"
}

# General interface to send notifications
send_notification() {
  # check all channels
  if [ -n "$DISCORD_WEBHOOK" ]; then
      send_discord_message "$1"
  fi

  if [ -n "$TELEGRAM_TOKEN" ] && [ -n "$TELEGRAM_USER_ID" ]; then
      send_telegram_message "$1"
  fi
}

# Add this near the top of the script, after the send_notification function is defined
trap 'send_notification "🛑 O script setup_init.sh foi encerrado."' EXIT

# Load environment variables
source oci.env

# Function to clean up and send notification
cleanup() {
    send_notification "🛑 Atenção! O Script de Criação de Instância OCI foi interrompido ou parado."
    kill $SCRIPT_PID
    exit 0
}

# Function to handle suspension (Ctrl+Z)
handle_suspend() {
    send_notification "⏸️ O Script de Criação de Instância OCI foi suspenso."
    kill -STOP $SCRIPT_PID
    kill -STOP $$
}

# Set up traps to catch various signals
trap cleanup SIGINT SIGTERM
trap handle_suspend SIGTSTP

# Run the Python program in the background
nohup python3 main.py > /dev/null 2>&1 &

# Store the PID of the background process
SCRIPT_PID=$!

# Function to check if the script is still running
is_script_running() {
    if ps -p $SCRIPT_PID > /dev/null; then
        return 0
    else
        return 1
    fi
}

# Check for the existence of ERROR_IN_CONFIG.log after running the Python program
sleep 5  # Wait for a few seconds to allow the program to run and create the log file (if applicable)
if [ -s "ERROR_IN_CONFIG.log" ]; then
    echo "❌ Erro ocorrido, verifique ERROR_IN_CONFIG.log e execute novamente o script"
    send_notification "😕 Ops! Há um erro na configuração. Verifique ERROR_IN_CONFIG.log e tente novamente!"
elif [ -s "INSTANCE_CREATED" ]; then
    echo "✅ Instância criada ou já existente atingiu o limite gratuito. Verifique o arquivo 'INSTANCE_CREATED'"
    send_notification "🎊 Ótimas notícias! Uma instância foi criada ou atingimos o limite do nível gratuito. Verifique o arquivo 'INSTANCE_CREATED' para detalhes!"
elif [ -s "launch_instance.log" ]; then
    echo "✅ Script está rodando com sucesso"
    send_notification "👍 Tudo certo! O script está rodando suavemente."
else
    echo "⏳ Não foi possível encontrar logs, aguardando 60s antes de verificar novamente"  
    sleep 60  # Wait for a 1 min to see if the file is populated
    if [ -s "launch_instance.log" ]; then
        echo "✅ Script está rodando com sucesso"
        send_notification "👍 Boas notícias! O script está rodando após um pequeno atraso."
    else
        echo "❌ Exceção não tratada ocorreu."
        send_notification "😱 Eita! Ocorreu uma exceção não tratada. Hora de investigar!"
    fi
fi

# Monitor the script and send a message when it stops
while is_script_running; do
    sleep 60
done

send_notification "🏁 O Script de Criação de Instância OCI terminou de rodar."

# Deactivate the virtual environment
deactivate

# Exit the script
exit 0
