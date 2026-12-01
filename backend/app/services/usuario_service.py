"""Gestão de usuários pelo administrador: listagem e pesquisa (tarefa 19)."""

from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app.models import PapelUsuario, Usuario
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
    if ativo is not None:
        filtros.append(Usuario.status.is_(ativo))

    base = select(Usuario).where(*filtros)
    total = db.scalar(select(func.count()).select_from(base.subquery())) or 0
    usuarios = db.scalars(
        base.order_by(Usuario.nome, Usuario.id).limit(por_pagina).offset((pagina - 1) * por_pagina)
    ).all()
    return list(usuarios), total
