"""Roda, uma vez, a rotina periódica: expira as reservas cujo prazo de pagamento terminou
(tarefa 53, CT03), conclui as reservas cujo horário terminou (tarefa 24) e reenvia os estornos
pendentes (tarefa 54).

A API já faz isso sozinha a cada ``EXPIRACAO_INTERVALO_SEGUNDOS``; este script serve para rodar
a rotina sob demanda ou por um agendador externo (cron).

Uso:
    python -m app.scripts.expirar_reservas
"""

from app.core.agendador import executar_expiracao


def main() -> None:
    total = executar_expiracao()
    print(f"Reservas expiradas: {total}")


if __name__ == "__main__":
    main()
