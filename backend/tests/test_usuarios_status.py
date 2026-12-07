"""Tarefas 21 e 55 — desativação e reativação de usuários pelo administrador (CT17, CT18) e
acesso à gestão de usuários restrito ao administrador."""

from datetime import time, timedelta

import pytest

from app.core.tempo import hoje_local
from app.main import app
from app.models import HorarioQuadra, PapelUsuario, StatusHorario

from .conftest import SENHA_TESTE


@pytest.fixture
def admin(login):
    return login(email="admin@muzzi.test", papel=PapelUsuario.ADMINISTRADOR)


@pytest.fixture
def dono(login):
    return login(email="dono@muzzi.test", papel=PapelUsuario.DONO_QUADRA)


def _alterar(client, headers, usuario_id, status):
    return client.patch(
        f"/api/usuarios/{usuario_id}/status", json={"status": status}, headers=headers
    )


def _login(client, email):
    resp = client.post("/api/auth/login", data={"username": email, "password": SENHA_TESTE})
    client.cookies.clear()
    return resp


# --- Desativação (CT17) ----------------------------------------------------------------------


def test_desativa_o_usuario(client, db, admin, dono):
    _, headers = admin
    usuario, _ = dono
    resp = _alterar(client, headers, usuario.id, False)
    assert resp.status_code == 200, resp.text
    corpo = resp.json()
    assert (corpo["id"], corpo["status"]) == (usuario.id, False)
    assert corpo["data_desativacao"].endswith("-03:00")
    db.refresh(usuario)
    assert usuario.status is False
    assert usuario.data_desativacao is not None


def test_usuario_desativado_perde_o_acesso_na_hora(client, admin, dono):
    _, headers_admin = admin
    usuario, headers_dono = dono
    assert client.get("/api/auth/me", headers=headers_dono).status_code == 200

    _alterar(client, headers_admin, usuario.id, False)

    # O token já emitido deixa de valer, sem esperar expirar.
    resp = client.get("/api/auth/me", headers=headers_dono)
    assert resp.status_code == 403
    assert resp.json()["code"] == "USUARIO_INATIVO"
    assert client.get("/api/quadras/minhas", headers=headers_dono).status_code == 403
    # E não consegue entrar de novo.
    resp = _login(client, "dono@muzzi.test")
    assert resp.status_code == 403
    assert resp.json()["code"] == "USUARIO_INATIVO"


def test_quadras_do_dono_desativado_somem_da_busca(client, admin, dono, nova_quadra):
    _, headers = admin
    usuario, _ = dono
    quadra = nova_quadra(usuario)
    _alterar(client, headers, usuario.id, False)
    assert client.get("/api/quadras").json()["total"] == 0
    assert client.get(f"/api/quadras/{quadra.id}").status_code == 404


def test_cliente_desativado_nao_faz_novas_reservas(client, db, admin, criar_usuario, nova_quadra):
    _, headers = admin
    dono = criar_usuario(email="outro-dono@muzzi.test")
    quadra = nova_quadra(dono)
    cliente = criar_usuario(
        email="ana@muzzi.test", nome="Ana Cliente", senha=None, papel=PapelUsuario.CLIENTE
    )
    horario = HorarioQuadra(
        quadra_id=quadra.id,
        data=hoje_local() + timedelta(days=3),
        hora_inicio=time(10),
        hora_fim=time(11),
        status=StatusHorario.DISPONIVEL,
    )
    db.add(horario)
    db.commit()
    corpo = {
        "quadra_id": quadra.id,
        "horario_id": horario.id,
        "quantidade_jogadores": 2,
        "nome": "Ana Cliente",
        "email": "ana@muzzi.test",
    }

    _alterar(client, headers, cliente.id, False)
    resp = client.post("/api/reservas", json=corpo)
    assert resp.status_code == 403
    assert resp.json()["code"] == "CLIENTE_INATIVO"

    _alterar(client, headers, cliente.id, True)
    assert client.post("/api/reservas", json=corpo).status_code == 201


def test_administrador_desativa_outro_administrador(client, admin, login):
    _, headers = admin
    outro, headers_outro = login(email="admin2@muzzi.test", papel=PapelUsuario.ADMINISTRADOR)
    assert _alterar(client, headers, outro.id, False).status_code == 200
    assert client.get("/api/usuarios", headers=headers_outro).status_code == 403


def test_nao_pode_desativar_a_propria_conta(client, db, admin):
    usuario, headers = admin
    resp = _alterar(client, headers, usuario.id, False)
    assert resp.status_code == 422
    assert resp.json()["code"] == "DESATIVAR_PROPRIA_CONTA"
    db.refresh(usuario)
    assert usuario.status is True


def test_reativar_a_propria_conta_ativa_nao_muda_nada(client, admin):
    usuario, headers = admin
    resp = _alterar(client, headers, usuario.id, True)
    assert resp.status_code == 200
    assert resp.json()["status"] is True


def test_desativar_de_novo_mantem_a_data(client, db, admin, dono):
    _, headers = admin
    usuario, _ = dono
    primeira = _alterar(client, headers, usuario.id, False).json()["data_desativacao"]
    segunda = _alterar(client, headers, usuario.id, False)
    assert segunda.status_code == 200
    assert segunda.json()["data_desativacao"] == primeira


# --- Reativação (CT18) -----------------------------------------------------------------------


def test_reativa_e_o_acesso_volta(client, db, admin, dono, nova_quadra):
    _, headers_admin = admin
    usuario, headers_dono = dono
    quadra = nova_quadra(usuario)
    _alterar(client, headers_admin, usuario.id, False)

    resp = _alterar(client, headers_admin, usuario.id, True)
    assert resp.status_code == 200
    assert (resp.json()["status"], resp.json()["data_desativacao"]) == (True, None)
    # O mesmo token volta a valer, o login funciona e a quadra reaparece.
    assert client.get("/api/auth/me", headers=headers_dono).status_code == 200
    assert _login(client, "dono@muzzi.test").status_code == 200
    assert client.get(f"/api/quadras/{quadra.id}").status_code == 200


def test_listagem_mostra_a_data_de_desativacao(client, admin, dono):
    _, headers = admin
    usuario, _ = dono
    _alterar(client, headers, usuario.id, False)
    [item] = client.get("/api/usuarios", params={"status": "false"}, headers=headers).json()[
        "itens"
    ]
    assert item["email"] == "dono@muzzi.test"
    assert item["data_desativacao"] is not None


# --- Erros -----------------------------------------------------------------------------------


def test_usuario_inexistente_da_404(client, admin):
    _, headers = admin
    resp = _alterar(client, headers, 999999, False)
    assert resp.status_code == 404
    assert resp.json()["code"] == "USUARIO_NAO_ENCONTRADO"


@pytest.mark.parametrize(
    ("corpo", "campo"),
    [
        ({}, "status"),
        ({"status": "talvez"}, "status"),
        ({"status": None}, "status"),
        ({"status": False, "papel": "administrador"}, "papel"),
    ],
)
def test_validacoes_do_corpo(client, admin, dono, corpo, campo):
    _, headers = admin
    usuario, _ = dono
    resp = client.patch(f"/api/usuarios/{usuario.id}/status", json=corpo, headers=headers)
    assert resp.status_code == 422
    assert campo in {e["campo"] for e in resp.json()["erros"]}


# --- Acesso só do administrador (tarefa 55) --------------------------------------------------


def test_sem_login_da_401(client, criar_usuario):
    usuario = criar_usuario(email="alvo@muzzi.test")
    resp = client.patch(f"/api/usuarios/{usuario.id}/status", json={"status": False})
    assert resp.status_code == 401


def test_dono_nao_altera_status(client, db, dono, criar_usuario):
    _, headers = dono
    alvo = criar_usuario(email="alvo@muzzi.test")
    resp = _alterar(client, headers, alvo.id, False)
    assert resp.status_code == 403
    assert resp.json()["code"] == "ACESSO_NEGADO"
    db.refresh(alvo)
    assert alvo.status is True


def _rotas_de_usuarios():
    """Rotas de /usuarios publicadas no OpenAPI (o mesmo que o Swagger mostra)."""
    return [
        (metodo.upper(), caminho)
        for caminho, operacoes in app.openapi()["paths"].items()
        if caminho.startswith("/api/usuarios")
        for metodo in operacoes
    ]


def test_toda_rota_de_usuarios_exige_administrador(client, dono):
    """Uma rota nova em /usuarios já nasce restrita, pela dependência no roteador."""
    _, headers = dono
    rotas = _rotas_de_usuarios()
    assert {m for m, _ in rotas} >= {"GET", "PATCH"}
    for metodo, caminho in rotas:
        url = caminho.replace("{usuario_id}", "1")
        resp = client.request(metodo, url, headers=headers, json={"status": True})
        assert resp.status_code == 403, (metodo, caminho)
        resp = client.request(metodo, url, json={"status": True})
        assert resp.status_code == 401, (metodo, caminho)
