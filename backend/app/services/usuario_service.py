"""Gestão de usuários pelo administrador: listagem e pesquisa (tarefa 19), desativação e
reativação (tarefa 21). As rotas só aceitam administradores (tarefa 55)."""

from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app.core.exceptions import NaoEncontradoError, RegraNegocioError
from app.db.base import utcnow
from app.models import PapelUsuario, Reserva, Usuario
from app.services import estorno_service, reserva_service
from app.services.quadra_service import escapar_like


def _contem(coluna, texto: str):
    return coluna.ilike(f"%{escapar_like(texto)}%", escape="\\")


def listar_usuarios(
    db: Session,
    *,
    pagina: int,
    por_pagina: int,
    nome: str | None = None,
    email: str | None = None,
    papel: PapelUsuario | None = None,
    somente_contas: bool = False,
    ativo: bool | None = None,
) -> tuple[list[Usuario], int]:
    """Todos os usuários (administradores, donos de quadra e clientes, ativos e inativos),
    ordenados por nome (RF05, CT15).

    ``nome`` casa por palavras (todas precisam aparecer); ``email`` casa por trecho. Os dois
    juntos precisam casar (CT16). Nenhum dos dois diferencia maiúsculas; no MySQL, o nome
    também ignora acentos.
    """
    filtros = [_contem(Usuario.nome, palavra) for palavra in (nome or "").split()]
    if email and email.strip():
        filtros.append(_contem(Usuario.email, email.strip()))
    if papel is not None:
        filtros.append(Usuario.papel == papel)
    if somente_contas:
        filtros.append(
            Usuario.papel.in_(
                (
                    PapelUsuario.ADMINISTRADOR,
                    PapelUsuario.DONO_QUADRA,
                )
            )
        )    
    if ativo is not None:
        filtros.append(Usuario.status.is_(ativo))

    base = select(Usuario).where(*filtros)
    total = db.scalar(select(func.count()).select_from(base.subquery())) or 0
    usuarios = db.scalars(
        base.order_by(Usuario.nome, Usuario.id).limit(por_pagina).offset((pagina - 1) * por_pagina)
    ).all()
    return list(usuarios), total


def alterar_status(
    db: Session, admin: Usuario, usuario_id: int, ativo: bool
) -> tuple[Usuario, list[Reserva]]:
    """Desativa (``ativo=False``) ou reativa (``ativo=True``) a conta (CT17, CT18). Devolve o
    usuário e as reservas canceladas pela desativação.

    - Desativada, a conta perde o acesso na hora: o login e qualquer requisição com um token
      já emitido respondem ``403 USUARIO_INATIVO``. As quadras de um dono desativado somem da
      busca e não aceitam reservas; um cliente desativado não faz nem paga reservas.
    - Na desativação, as reservas afetadas são canceladas
      (``reserva_service.cancelar_reservas_do_usuario_desativado``): as não pagas do cliente
      e as futuras das quadras do dono, estas com estorno integral.
    - Reativada, o acesso volta; as reservas canceladas continuam canceladas.
    - ``data_desativacao`` guarda quando a conta foi desativada (nula quando ativa).
    - O administrador não pode desativar a própria conta (``422 DESATIVAR_PROPRIA_CONTA``),
      para que sempre reste quem possa reativar as demais.
    - Pedir o status que a conta já tem não muda nada (nem a ``data_desativacao``).
    """
    usuario = db.get(Usuario, usuario_id, with_for_update=True)
    if usuario is None:
        raise NaoEncontradoError("Usuário não encontrado.", code="USUARIO_NAO_ENCONTRADO")
    if usuario.id == admin.id and not ativo:
        raise RegraNegocioError(
            "Você não pode desativar a sua própria conta.", code="DESATIVAR_PROPRIA_CONTA"
        )
    if usuario.status == ativo:
        return usuario, []

    usuario.status = ativo
    usuario.data_desativacao = None if ativo else utcnow()
    canceladas, estornos = [], []
    if not ativo:
        canceladas, estornos = reserva_service.cancelar_reservas_do_usuario_desativado(
            db, usuario, admin
        )
    db.commit()  # os cancelamentos valem mesmo que o provedor falhe: o estorno fica pendente

    for estorno in estornos:  # devolve o valor pago pelo provedor de pagamento (tarefa 54)
        estorno_service.processar_estorno(db, estorno.id)
    for reserva in canceladas:
        db.refresh(reserva)
    return usuario, canceladas
