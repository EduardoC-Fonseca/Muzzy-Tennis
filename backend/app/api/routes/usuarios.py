"""Gestão de usuários pelo administrador: listagem e pesquisa (tarefa 19), desativação e
reativação (tarefa 21).

Todas as rotas deste módulo exigem um administrador (tarefa 55): a dependência fica no próprio
roteador, para que uma rota nova não fique aberta por esquecimento.
"""

from typing import Annotated

from fastapi import APIRouter, BackgroundTasks, Depends, Query

from app.api.deps import AdminAtual, DbSession, exigir_papel
from app.models import PapelUsuario
from app.schemas.common import Pagina
from app.schemas.usuario import UsuarioAdmin, UsuarioStatusAlterado, UsuarioStatusAlterar
from app.services import notificacao, usuario_service

router = APIRouter(
    prefix="/usuarios",
    tags=["Usuários"],
    dependencies=[Depends(exigir_papel(PapelUsuario.ADMINISTRADOR))],
)


@router.get(
    "",
    response_model=Pagina[UsuarioAdmin],
    summary="Listar e pesquisar usuários (administrador)",
)
def listar_usuarios(
    db: DbSession,
    nome: Annotated[
        str | None,
        Query(max_length=150, description="Parte do nome; todas as palavras devem constar"),
    ] = None,
    email: Annotated[str | None, Query(max_length=150, description="Parte do e-mail")] = None,
    papel: Annotated[PapelUsuario | None, Query(description="Só usuários deste papel")] = None,
    somente_contas: Annotated[bool, Query(description="Apenas administradores e donos de quadra")] = False,
    status: Annotated[
        bool | None, Query(description="true: só ativos; false: só inativos; sem ele, todos")
    ] = None,
    pagina: Annotated[int, Query(ge=1, description="Página, a partir de 1")] = 1,
    por_pagina: Annotated[int, Query(ge=1, le=100, description="Itens por página (máx. 100)")] = 20,
) -> Pagina[UsuarioAdmin]:
    """Todos os usuários da plataforma, com nome, e-mail, papel, status e
    ``data_desativacao``, ordenados por nome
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
        somente_contas=somente_contas,
        ativo=status,
        pagina=pagina,
        por_pagina=por_pagina,
    )
    itens = [UsuarioAdmin.model_validate(u) for u in usuarios]
    return Pagina[UsuarioAdmin].montar(itens, total, pagina, por_pagina)


@router.patch(
    "/{usuario_id}/status",
    response_model=UsuarioStatusAlterado,
    summary="Desativar ou reativar um usuário (administrador)",
)
def alterar_status_do_usuario(
    usuario_id: int,
    dados: UsuarioStatusAlterar,
    db: DbSession,
    admin: AdminAtual,
    tarefas: BackgroundTasks,
) -> UsuarioStatusAlterado:
    """``{"status": false}`` desativa a conta e ``{"status": true}`` a reativa (RF05, HU05,
    CT17, CT18). Vale para administradores, donos de quadra e clientes.

    - Desativada: o login e as requisições com um token já emitido respondem
      ``403 USUARIO_INATIVO``; as quadras de um dono somem da busca e não aceitam reservas; um
      cliente não faz nem paga reservas (``403 CLIENTE_INATIVO``).
    - Reservas canceladas na desativação, com o motivo em ``cancelamento.motivo``:
      - do cliente, as **não pagas** (o horário é liberado);
      - das quadras do dono, as aguardando pagamento e as confirmadas cujo horário ainda não
        começou, com **estorno de 100%** do valor pago, sem a regra das 24 horas.
      Cada cliente afetado recebe um e-mail. ``reservas_canceladas`` diz quantas foram.
    - Reativada: o acesso volta; as reservas canceladas continuam canceladas.
    - Repetir o status atual não muda nada.

    Erros: ``401``, ``403 ACESSO_NEGADO`` (quem não é administrador),
    ``404 USUARIO_NAO_ENCONTRADO``, ``422 DESATIVAR_PROPRIA_CONTA`` e ``422 VALIDACAO``.
    """
    usuario, canceladas = usuario_service.alterar_status(db, admin, usuario_id, dados.status)
    for reserva in canceladas:
        tarefas.add_task(
            notificacao.enviar_email, notificacao.aviso_de_cancelamento_ao_cliente(reserva)
        )
    return UsuarioStatusAlterado(
        **UsuarioAdmin.model_validate(usuario).model_dump(), reservas_canceladas=len(canceladas)
    )
