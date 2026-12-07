"""Tarefa 19 — listagem e pesquisa de usuários pelo administrador (CT15, CT16)."""

import pytest

from app.models import PapelUsuario

URL = "/api/usuarios"


@pytest.fixture
def admin(login):
    return login(email="admin@muzzi.test", papel=PapelUsuario.ADMINISTRADOR)


@pytest.fixture
def usuarios(criar_usuario):
    """Usuários de todos os papéis, ativos e inativos. Os nomes definem a ordem."""
    return {
        "maria": criar_usuario(email="maria.souza@muzzi.test", nome="Maria Souza"),
        "joao": criar_usuario(
            email="joao@exemplo.com", nome="João Pedro", papel=PapelUsuario.DONO_QUADRA
        ),
        "ana": criar_usuario(
            email="ana@cliente.test", nome="Ana Cliente", senha=None, papel=PapelUsuario.CLIENTE
        ),
        "bruno": criar_usuario(
            email="bruno@cliente.test",
            nome="Bruno Silva",
            senha=None,
            papel=PapelUsuario.CLIENTE,
            status=False,
        ),
    }


def _emails(resp):
    assert resp.status_code == 200, resp.text
    return [u["email"] for u in resp.json()["itens"]]


def _listar(client, headers, **params):
    return client.get(URL, params=params, headers=headers)


def test_lista_todos_os_usuarios_ordenados_por_nome(client, admin, usuarios):
    _, headers = admin
    resp = _listar(client, headers)
    assert _emails(resp) == [
        "ana@cliente.test",
        "bruno@cliente.test",
        "joao@exemplo.com",
        "maria.souza@muzzi.test",
        "admin@muzzi.test",  # "Usuário Teste", nome padrão do login
    ]
    assert resp.json()["total"] == 5


def test_traz_nome_email_papel_e_status_sem_senha(client, admin, usuarios):
    _, headers = admin
    itens = _listar(client, headers, email="bruno").json()["itens"]
    assert len(itens) == 1
    bruno = itens[0]
    assert (bruno["nome"], bruno["email"], bruno["papel"], bruno["status"]) == (
        "Bruno Silva",
        "bruno@cliente.test",
        "cliente",
        False,
    )
    assert set(bruno) == {
        "id",
        "nome",
        "email",
        "telefone",
        "papel",
        "status",
        "criado_em",
        "data_desativacao",
    }
    assert bruno["criado_em"].endswith("-03:00")


# --- Pesquisa (CT16) -------------------------------------------------------------------------


def test_pesquisa_por_nome_sem_diferenciar_maiusculas(client, admin, usuarios):
    _, headers = admin
    assert _emails(_listar(client, headers, nome="MARIA")) == ["maria.souza@muzzi.test"]
    assert _emails(_listar(client, headers, nome="silva")) == ["bruno@cliente.test"]


def test_pesquisa_por_nome_exige_todas_as_palavras(client, admin, usuarios):
    _, headers = admin
    assert _emails(_listar(client, headers, nome="pedro joão")) == ["joao@exemplo.com"]
    assert _emails(_listar(client, headers, nome="maria pedro")) == []


def test_pesquisa_por_nome_ignora_acentos_no_mysql(client, db, admin, usuarios):
    if db.bind.dialect.name != "mysql":
        pytest.skip("acentos são ignorados pela collation do MySQL (utf8mb4_0900_ai_ci)")
    _, headers = admin
    assert _emails(_listar(client, headers, nome="joao")) == ["joao@exemplo.com"]


def test_pesquisa_por_email(client, admin, usuarios):
    _, headers = admin
    assert _emails(_listar(client, headers, email="@cliente.test")) == [
        "ana@cliente.test",
        "bruno@cliente.test",
    ]
    assert _emails(_listar(client, headers, email="EXEMPLO")) == ["joao@exemplo.com"]


def test_pesquisa_por_nome_e_email_juntos(client, admin, usuarios):
    _, headers = admin
    assert _emails(_listar(client, headers, nome="ana", email="cliente")) == ["ana@cliente.test"]
    assert _emails(_listar(client, headers, nome="maria", email="cliente")) == []


def test_curingas_sao_literais(client, admin, usuarios):
    _, headers = admin
    assert _emails(_listar(client, headers, email="%")) == []
    assert _emails(_listar(client, headers, email="_")) == []


def test_pesquisa_em_branco_e_ignorada(client, admin, usuarios):
    _, headers = admin
    assert len(_emails(_listar(client, headers, nome="  ", email=" "))) == 5


def test_nenhum_resultado(client, admin, usuarios):
    _, headers = admin
    corpo = _listar(client, headers, nome="Inexistente").json()
    assert (corpo["itens"], corpo["total"], corpo["total_paginas"]) == ([], 0, 0)


# --- Filtros e paginação ---------------------------------------------------------------------


def test_filtro_por_papel(client, admin, usuarios):
    _, headers = admin
    assert _emails(_listar(client, headers, papel="cliente")) == [
        "ana@cliente.test",
        "bruno@cliente.test",
    ]
    assert _emails(_listar(client, headers, papel="administrador")) == ["admin@muzzi.test"]


def test_filtro_por_status(client, admin, usuarios):
    _, headers = admin
    assert _emails(_listar(client, headers, status="false")) == ["bruno@cliente.test"]
    assert len(_emails(_listar(client, headers, status="true"))) == 4


def test_paginacao(client, admin, usuarios):
    _, headers = admin
    resp = _listar(client, headers, pagina=2, por_pagina=2)
    assert _emails(resp) == ["joao@exemplo.com", "maria.souza@muzzi.test"]
    corpo = resp.json()
    assert (corpo["total"], corpo["pagina"], corpo["por_pagina"], corpo["total_paginas"]) == (
        5,
        2,
        2,
        3,
    )


@pytest.mark.parametrize(
    "params",
    [
        {"papel": "gerente"},
        {"status": "talvez"},
        {"pagina": 0},
        {"por_pagina": 101},
        {"nome": "x" * 151},
    ],
)
def test_parametros_invalidos_dao_422(client, admin, params):
    _, headers = admin
    resp = _listar(client, headers, **params)
    assert resp.status_code == 422
    assert resp.json()["code"] == "VALIDACAO"


# --- Acesso ----------------------------------------------------------------------------------


def test_sem_login_da_401(client):
    resp = client.get(URL)
    assert resp.status_code == 401
    assert resp.json()["code"] == "NAO_AUTENTICADO"


def test_dono_de_quadra_nao_lista_usuarios(client, login):
    _, headers = login(email="dono@muzzi.test", papel=PapelUsuario.DONO_QUADRA)
    resp = client.get(URL, headers=headers)
    assert resp.status_code == 403
    assert resp.json()["code"] == "ACESSO_NEGADO"
