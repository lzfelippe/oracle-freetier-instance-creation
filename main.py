import time
import sys
import logging
import signal
from app.config import config
from app.notifications import notifications
from app.oci_client import oci_client

# Configure root logger
logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s - %(name)s - %(levelname)s - %(message)s",
    handlers=[
        logging.StreamHandler(sys.stdout),
        logging.FileHandler("bot.log")
    ]
)
log = logging.getLogger("main")

def signal_handler(sig, frame):
    log.info("🛑 Sinal de término recebido. Encerrando graciosamente...")
    notifications.send_message("🛑 O Script de Criação de Instância OCI foi parado manualmente.")
    sys.exit(0)

def main():
    # Register signal handlers
    signal.signal(signal.SIGINT, signal_handler)
    signal.signal(signal.SIGTERM, signal_handler)

    notifications.send_message("🚀 Script de Criação de Instância OCI: Inicializando!")

    try:
        while True:
            try:
                success = oci_client.launch_instance()
                if success:
                    log.info("✅ Instância criada com sucesso! Saindo.")
                    break
                
                log.info(f"⏳ Instância não criada. Tentando novamente em {config.WAIT_TIME} segundos...")
                time.sleep(config.WAIT_TIME)

            except Exception as e:
                # If launch_instance raises a non-retryable exception, it's caught here
                # Retryable exceptions are logged and return False inside launch_instance
                log.error(f"❌ Erro crítico no loop principal: {e}")
                # We might want to exit on critical errors or keep retrying depending on strategy
                # For now, let's wait longer and retry, or exit if it's fatal (which oci_client handles via raise)
                time.sleep(config.WAIT_TIME)
                
    except Exception as e:
        log.critical(f"❌ Exceção não tratada: {e}")
        notifications.notify_failure(str(e))
        sys.exit(1)

if __name__ == "__main__":
    main()
