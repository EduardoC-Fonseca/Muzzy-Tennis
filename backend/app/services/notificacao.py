"""Envio de e-mails da plataforma:

- ao cliente, quando a reserva é criada e quando o pagamento é confirmado, com o código da
  reserva e o link da tela de cancelamento (tarefa 69);
- ao cliente, quando a reserva é concluída (o horário terminou), pedindo a avaliação da quadra,
  com o link da tela de avaliação (tarefa 24);
- ao dono da quadra, quando uma reserva é cancelada (tarefa 16, CT14);
- ao cliente, quando a reserva é cancelada pela administração ao desativar uma conta
  (tarefa 21), com o motivo e o valor devolvido.

Com ``SMTP_HOST`` configurado, o e-mail é enviado por SMTP. Sem ele (desenvolvimento), nada é
enviado e o conteúdo vai para o log da API. O e-mail é enviado depois da resposta, em segundo
plano: uma falha no envio é registrada no log e não desfaz a operação.
"""

import logging
import smtplib
from dataclasses import dataclass
from datetime import datetime, timedelta
from email.message import EmailMessage
from urllib.parse import urlencode

from app.core.config import settings
from app.core.tempo import utc_para_local
from app.models import Reserva
from app.models.avaliacao import COMENTARIO_MAX, NOTA_MAX, NOTA_MIN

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


def _quando(reserva: Reserva) -> str:
    horario = reserva.horario
    return f"{horario.data:%d/%m/%Y}, das {horario.hora_inicio:%H:%M} às {horario.hora_fim:%H:%M}"


def _data_hora(momento: datetime) -> str:
    return f"{momento:%d/%m/%Y} às {momento:%H:%M}"


def link_de_cancelamento(codigo: str) -> str:
    """Link da tela de cancelamento do front-end, com o código da reserva já preenchido. A tela
    chama ``POST /reservas/{codigo}/cancelamento``."""
    base = settings.frontend_url.rstrip("/")
    return f"{base}{settings.frontend_rota_cancelamento}?{urlencode({'codigo': codigo})}"


def link_de_avaliacao(codigo: str) -> str:
    """Link da tela de avaliação do front-end, com o código da reserva já preenchido. A tela
    chama ``POST /reservas/{codigo}/avaliacao``."""
    base = settings.frontend_url.rstrip("/")
    return f"{base}{settings.frontend_rota_avaliacao}?{urlencode({'codigo': codigo})}"


def _dados_da_reserva(reserva: Reserva) -> list[str]:
    quadra = reserva.quadra
    endereco = quadra.endereco + (f", {quadra.numero}" if quadra.numero else "")
    linhas = [
        f"Código da reserva: {reserva.codigo}",
        f"Quadra: {quadra.nome}",
        f"Endereço: {endereco}, {quadra.bairro}, {quadra.cidade}/{quadra.estado}",
        f"Data e horário: {_quando(reserva)}",
        f"Jogadores: {reserva.quantidade_jogadores}",
        f"Valor: {_reais(reserva.valor_total)}",
    ]
    if reserva.observacoes:
        linhas.append(f"Observações: {reserva.observacoes}")
    return linhas


def _instrucoes_de_cancelamento(reserva: Reserva) -> list[str]:
    return [
        "Para cancelar, acesse o link abaixo (ele já traz o código da reserva):",
        link_de_cancelamento(reserva.codigo),
    ]


def confirmacao_da_reserva_ao_cliente(reserva: Reserva) -> MensagemEmail:
    """E-mail enviado ao cliente quando a reserva é criada (aguardando pagamento)."""
    prazo = utc_para_local(reserva.expira_em)
    linhas = [
        f"Olá, {reserva.cliente.nome}.",
        "",
        "Recebemos a sua reserva. Ela só fica garantida depois do pagamento.",
        "",
        *_dados_da_reserva(reserva),
        "Situação: aguardando pagamento",
        "",
        f"Pague até {_data_hora(prazo)}. Depois disso, a reserva expira e o horário é "
        "liberado para outras pessoas.",
        "",
        *_instrucoes_de_cancelamento(reserva),
        "",
        "Guarde este e-mail: o código da reserva é usado para pagar, consultar e cancelar.",
        "",
        "Muzzi Tennis",
    ]
    return MensagemEmail(
        para=reserva.cliente.email,
        assunto=f"Reserva {reserva.codigo} recebida: {reserva.quadra.nome}, {_quando(reserva)}",
        corpo="\n".join(linhas),
    )


def confirmacao_do_pagamento_ao_cliente(reserva: Reserva) -> MensagemEmail:
    """E-mail enviado ao cliente quando o pagamento é aprovado e a reserva é confirmada."""
    horario = reserva.horario
    limite = datetime.combine(horario.data, horario.hora_inicio) - timedelta(
        hours=settings.cancelamento_antecedencia_horas
    )
    percentual = settings.estorno_percentual_dentro_prazo
    devolucao = f"com devolução de {percentual}% do valor pago" if percentual else "sem devolução"
    linhas = [
        f"Olá, {reserva.cliente.nome}.",
        "",
        "Pagamento confirmado: a sua reserva está garantida.",
        "",
        *_dados_da_reserva(reserva),
        "Situação: confirmada",
        "",
        f"Você pode cancelar até {settings.cancelamento_antecedencia_horas} horas antes do início "
        f"do horário (até {_data_hora(limite)}), {devolucao}. Depois disso, o cancelamento "
        "não é mais possível.",
        "",
        *_instrucoes_de_cancelamento(reserva),
        "",
        "Bom jogo!",
        "Muzzi Tennis",
    ]
    return MensagemEmail(
        para=reserva.cliente.email,
        assunto=f"Reserva {reserva.codigo} confirmada: {reserva.quadra.nome}, {_quando(reserva)}",
        corpo="\n".join(linhas),
    )


def pedido_de_avaliacao_ao_cliente(reserva: Reserva) -> MensagemEmail:
    """E-mail enviado ao cliente quando a reserva é concluída (o horário terminou), pedindo a
    avaliação da quadra (tarefa 24)."""
    quadra = reserva.quadra
    linhas = [
        f"Olá, {reserva.cliente.nome}.",
        "",
        f"Esperamos que o jogo na quadra {quadra.nome} tenha sido ótimo! Conte como foi a sua "
        "experiência: a sua avaliação ajuda outros jogadores a escolher onde jogar.",
        "",
        *_dados_da_reserva(reserva),
        "Situação: concluída",
        "",
        "Para avaliar, acesse o link abaixo (ele já traz o código da reserva):",
        link_de_avaliacao(reserva.codigo),
        "",
        f"Dê uma nota de {NOTA_MIN} a {NOTA_MAX} estrelas e, se quiser, deixe um comentário de "
        f"até {COMENTARIO_MAX} caracteres. Cada reserva pode ser avaliada uma vez.",
        "",
        "Obrigado por jogar com a gente!",
        "Muzzi Tennis",
    ]
    return MensagemEmail(
        para=reserva.cliente.email,
        assunto=f"Reserva {reserva.codigo} concluída: avalie a {quadra.nome}",
        corpo="\n".join(linhas),
    )


def aviso_de_cancelamento_ao_dono(reserva: Reserva) -> MensagemEmail:
    """Monta o aviso do CT14 com os dados já carregados (o envio roda depois da requisição,
    quando a sessão do banco não está mais disponível)."""
    quadra, cliente = reserva.quadra, reserva.cliente
    cancelamento = reserva.cancelamento
    quando = _quando(reserva)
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


def aviso_de_cancelamento_ao_cliente(reserva: Reserva) -> MensagemEmail:
    """E-mail ao cliente cuja reserva foi cancelada pela administração (tarefa 21), com o
    motivo registrado no cancelamento e o valor devolvido."""
    cancelamento = reserva.cancelamento
    estornado = sum((e.valor for e in cancelamento.estornos), 0) if cancelamento else 0
    linhas = [
        f"Olá, {reserva.cliente.nome}.",
        "",
        f"A sua reserva {reserva.codigo} foi cancelada.",
        "",
        f"Motivo: {cancelamento.motivo}" if cancelamento and cancelamento.motivo else "",
        "",
        *_dados_da_reserva(reserva),
        "Situação: cancelada",
        "",
        f"Valor devolvido: {_reais(estornado)}. A devolução é feita pelo mesmo meio de pagamento."
        if estornado
        else "Nada foi cobrado por esta reserva.",
        "",
        "Pedimos desculpas pelo transtorno.",
        "Muzzi Tennis",
    ]
    return MensagemEmail(
        para=reserva.cliente.email,
        assunto=f"Reserva {reserva.codigo} cancelada: {reserva.quadra.nome}, {_quando(reserva)}",
        corpo="\n".join(linhas),
    )
