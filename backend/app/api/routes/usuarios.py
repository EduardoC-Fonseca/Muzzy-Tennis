"""Gestão de usuários pelo administrador: listagem e pesquisa (tarefa 19)."""

from typing import Annotated

from fastapi import APIRouter, Query

from app.api.deps import AdminAtual, DbSession
from app.models import PapelUsuario
from app.schemas.common import Pagina
from app.schemas.usuario import UsuarioPublico
from app.services import usuario_service

router = APIRouter(prefix="/usuarios", tags=["Usuários"])


@router.get(
    "",
    response_model=Pagina[UsuarioPublico],
    summary="Listar e pesquisar usuários (administrador)",
)
def listar_usuarios(
    db: DbSession,
    _admin: AdminAtual,
    nome: Annotated[
        str | None,
        Query(max_length=150, description="Parte do nome; todas as palavras devem constar"),
    ] = None,
    email: Annotated[str | None, Query(max_length=150, description="Parte do e-mail")] = None,
    papel: Annotated[PapelUsuario | None, Query(description="Só usuários deste papel")] = None,
    status: Annotated[
        bool | None, Query(description="true: só ativos; false: só inativos; sem ele, todos")
    ] = None,
    pagina: Annotated[int, Query(ge=1, description="Página, a partir de 1")] = 1,
    por_pagina: Annotated[int, Query(ge=1, le=100, description="Itens por página (máx. 100)")] = 20,
) -> Pagina[UsuarioPublico]:
    """Todos os usuários da plataforma, com nome, e-mail, papel e status, ordenados por nome
    (RF05, HU05, CT15). Inclui administradores, donos de quadra e clientes, ativos e inativos.

    Pesquisa (CT16): ``nome`` (todas as palavras precisam aparecer) e ``email`` (trecho do
    e-mail), sem diferenciar maiúsculas; enviados juntos, os dois precisam casar.

    Erros: ``401`` (sem login) e ``403 ACESSO_NEGADO`` (quem não é administrador).
    """
    usuarios, total = usuario_service.listar_usuarios(
        db,
        nome=nome,
        email=email,
        papel=papel,
        ativo=status,
        pagina=pagina,
        por_pagina=por_pagina,
    )
    itens = [UsuarioPublico.model_validate(u) for u in usuarios]
    return Pagina[UsuarioPublico].montar(itens, total, pagina, por_pagina)
