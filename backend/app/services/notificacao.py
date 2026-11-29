"""Envio de e-mails da plataforma. Hoje: aviso ao dono da quadra quando uma reserva é cancelada
(tarefa 16, CT14).

Com ``SMTP_HOST`` configurado, o e-mail é enviado por SMTP. Sem ele (desenvolvimento), nada é
enviado e o conteúdo vai para o log da API. Uma falha no envio é registrada no log e não
desfaz o cancelamento: o e-mail é enviado depois da resposta, em segundo plano.
"""

import logging
import smtplib
from dataclasses import dataclass
from email.message import EmailMessage

from app.core.config import settings
from app.models import Reserva

logger = logging.getLogger(__name__)


@dataclass(frozen=True)
class MensagemEmail:
    para: str
    assunto: str
    corpo: str


def enviar_email(mensagem: MensagemEmail) -> None:
    if not settings.smtp_host:
        logger.info(
            "E-mail não enviado (SMTP_HOST não configurado).\nPara: %s\nAssunto: %s\n\n%s",
            mensagem.para,
            mensagem.assunto,
            mensagem.corpo,
        )
        return

    email = EmailMessage()
    email["From"] = settings.email_remetente
    email["To"] = mensagem.para
    email["Subject"] = mensagem.assunto
    email.set_content(mensagem.corpo)
    try:
        with smtplib.SMTP(settings.smtp_host, settings.smtp_port, timeout=10) as smtp:
            if settings.smtp_starttls:
                smtp.starttls()
            if settings.smtp_usuario:
                smtp.login(settings.smtp_usuario, settings.smtp_senha or "")
            smtp.send_message(email)
    except (OSError, smtplib.SMTPException):
        logger.exception("Falha ao enviar e-mail para %s (%s)", mensagem.para, mensagem.assunto)


def _reais(valor) -> str:
    return f"R$ {valor:,.2f}".replace(",", "X").replace(".", ",").replace("X", ".")


def aviso_de_cancelamento_ao_dono(reserva: Reserva) -> MensagemEmail:
    """Monta o aviso do CT14 com os dados já carregados (o envio roda depois da requisição,
    quando a sessão do banco não está mais disponível)."""
    quadra, horario, cliente = reserva.quadra, reserva.horario, reserva.cliente
    cancelamento = reserva.cancelamento
    quando = f"{horario.data:%d/%m/%Y}, das {horario.hora_inicio:%H:%M} às {horario.hora_fim:%H:%M}"
    linhas = [
        f"Olá, {quadra.dono.nome}.",
        "",
        f"A reserva {reserva.codigo} da quadra {quadra.nome} foi cancelada pelo cliente.",
        "",
        f"Horário: {quando} (o horário voltou a ficar disponível).",
        f"Cliente: {cliente.nome} ({cliente.email}"
        + (f", {cliente.telefone})" if cliente.telefone else ")"),
        f"Jogadores: {reserva.quantidade_jogadores}",
        f"Valor da reserva: {_reais(reserva.valor_total)}",
    ]
    estornado = sum((e.valor for e in cancelamento.estornos), 0) if cancelamento else 0
    if estornado:
        linhas.append(f"Valor devolvido ao cliente: {_reais(estornado)}")
    if cancelamento and cancelamento.motivo:
        linhas.append(f"Motivo informado: {cancelamento.motivo}")
    linhas += ["", "Muzzi Tennis"]
    return MensagemEmail(
        para=quadra.dono.email,
        assunto=f"Reserva cancelada: {quadra.nome}, {quando}",
        corpo="\n".join(linhas),
    )
