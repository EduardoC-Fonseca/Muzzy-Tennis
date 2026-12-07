"""Tarefa 68 — edição dos dados da quadra pelo dono."""

from datetime import time, timedelta
from decimal import Decimal

import pytest

from app.core.tempo import hoje_local
from app.models import FotoQuadra, HorarioQuadra, PapelUsuario, Quadra, Reserva, StatusHorario
from tests.conftest import SENHA_TESTE
from tests.test_quadras_cadastro import payload

QUADRAS = "/api/quadras"


@pytest.fixture
def dono(login):
    return login(email="dono@muzzi.test")


@pytest.fixture
def quadra(client, dono):
    _, headers = dono
    resp = client.post(QUADRAS, json=payload(), headers=headers)
    assert resp.status_code == 201, resp.text
    return resp.json()


def _editar(client, quadra_id, headers, **campos):
    return client.patch(f"{QUADRAS}/{quadra_id}", json=campos, headers=headers)


# --- Edição ----------------------------------------------------------------------------------


def test_dono_edita_campos_da_quadra(client, dono, quadra):
    _, headers = dono
    resp = _editar(
        client,
        quadra["id"],
        headers,
        nome="Quadra Nova",
        descricao="Reformada em 2026.",
        tipo_piso="rapida",
        coberta=False,
        limite_jogadores=2,
        preco_hora="95.50",
    )
    assert resp.status_code == 200, resp.text
    corpo = resp.json()
    assert corpo["nome"] == "Quadra Nova"
    assert corpo["descricao"] == "Reformada em 2026."
    assert corpo["tipo_piso"] == "rapida"
    assert corpo["coberta"] is False
    assert corpo["limite_jogadores"] == 2
    assert corpo["preco_hora"] == 95.5
    # O que não foi enviado continua igual.
    assert corpo["endereco"] == quadra["endereco"]
    assert corpo["cidade"] == quadra["cidade"]
    assert corpo["cep"] == quadra["cep"]

    detalhe = client.get(f"{QUADRAS}/{quadra['id']}").json()
    assert detalhe["nome"] == "Quadra Nova"


def test_edicao_parcial_altera_so_o_campo_enviado(client, dono, quadra):
    _, headers = dono
    corpo = _editar(client, quadra["id"], headers, preco_hora=120).json()
    assert corpo["preco_hora"] == 120.0
    for campo in ("nome", "descricao", "tipo_piso", "coberta", "limite_jogadores", "bairro"):
        assert corpo[campo] == quadra[campo]


def test_endereco_e_normalizado_como_no_cadastro(client, dono, quadra):
    _, headers = dono
    corpo = _editar(
        client,
        quadra["id"],
        headers,
        endereco="  Av. Brasil ",
        bairro="Carneirinhos",
        cidade="Ipatinga",
        estado="sp",
        cep="35160123",
    ).json()
    assert corpo["endereco"] == "Av. Brasil"
    assert corpo["estado"] == "SP"
    assert corpo["cep"] == "35160-123"


@pytest.mark.parametrize("numero", [None, ""])
def test_numero_pode_ser_apagado(client, dono, quadra, numero):
    _, headers = dono
    assert _editar(client, quadra["id"], headers, numero=numero).json()["numero"] is None


def test_edicao_mantem_as_fotos(client, db, dono, quadra):
    db.add(FotoQuadra(quadra_id=quadra["id"], url="/uploads/x.jpg", principal=True, ordem=0))
    db.commit()
    _, headers = dono
    corpo = _editar(client, quadra["id"], headers, nome="Outra").json()
    assert [f["url"] for f in corpo["fotos"]] == ["/uploads/x.jpg"]


def test_atualizado_em_muda(client, db, dono, quadra):
    _, headers = dono
    q = db.get(Quadra, quadra["id"])
    antes = q.atualizado_em - timedelta(minutes=5)
    q.atualizado_em = antes
    db.commit()
    _editar(client, quadra["id"], headers, nome="Outra")
    db.refresh(q)
    assert q.atualizado_em > antes


# --- Ativar e desativar ----------------------------------------------------------------------


def test_desativar_tira_da_busca_e_reativar_devolve(client, dono, quadra):
    _, headers = dono
    corpo = _editar(client, quadra["id"], headers, ativa=False).json()
    assert corpo["ativa"] is False
    assert client.get(QUADRAS).json()["total"] == 0
    assert client.get(f"{QUADRAS}/{quadra['id']}").status_code == 404
    # O dono continua vendo a quadra, inclusive na lista dele.
    assert client.get(f"{QUADRAS}/{quadra['id']}", headers=headers).status_code == 200
    assert client.get(f"{QUADRAS}/minhas", headers=headers).json()["total"] == 1

    assert _editar(client, quadra["id"], headers, ativa=True).json()["ativa"] is True
    assert client.get(QUADRAS).json()["total"] == 1


def test_quadra_desativada_nao_aceita_reservas(client, db, dono, quadra):
    _, headers = dono
    h = HorarioQuadra(
        quadra_id=quadra["id"],
        data=hoje_local() + timedelta(days=2),
        hora_inicio=time(10),
        hora_fim=time(11),
        status=StatusHorario.DISPONIVEL,
    )
    db.add(h)
    db.commit()
    _editar(client, quadra["id"], headers, ativa=False)
    resp = client.post(
        "/api/reservas",
        json={
            "quadra_id": quadra["id"],
            "horario_id": h.id,
            "quantidade_jogadores": 2,
            "nome": "Ana Cliente",
            "email": "ana@muzzi.test",
        },
    )
    assert resp.status_code == 404


# --- Efeito sobre reservas -------------------------------------------------------------------


def _reservar(client, db, quadra_id, jogadores=4):
    h = HorarioQuadra(
        quadra_id=quadra_id,
        data=hoje_local() + timedelta(days=2),
        hora_inicio=time(10),
        hora_fim=time(11),
        status=StatusHorario.DISPONIVEL,
    )
    db.add(h)
    db.commit()
    resp = client.post(
        "/api/reservas",
        json={
            "quadra_id": quadra_id,
            "horario_id": h.id,
            "quantidade_jogadores": jogadores,
            "nome": "Ana Cliente",
            "email": "ana@muzzi.test",
        },
    )
    assert resp.status_code == 201, resp.text
    return resp.json()["codigo"], h


def test_reserva_existente_mantem_valor_e_jogadores(client, db, dono, quadra):
    _, headers = dono
    codigo, _ = _reservar(client, db, quadra["id"], jogadores=4)
    _editar(client, quadra["id"], headers, preco_hora=200, limite_jogadores=2)
    reserva = db.query(Reserva).filter_by(codigo=codigo).one()
    db.refresh(reserva)
    assert reserva.valor_total == Decimal("80.00")
    assert reserva.quantidade_jogadores == 4


def test_novo_preco_vale_para_horarios_sem_preco_proprio(client, db, dono, quadra):
    _, headers = dono
    h = HorarioQuadra(
        quadra_id=quadra["id"],
        data=hoje_local() + timedelta(days=2),
        hora_inicio=time(15),
        hora_fim=time(16),
        status=StatusHorario.DISPONIVEL,
    )
    db.add(h)
    db.commit()
    _editar(client, quadra["id"], headers, preco_hora=110)
    [horario] = client.get(f"{QUADRAS}/{quadra['id']}/horarios").json()
    assert horario["preco_efetivo"] == 110.0


def test_novo_limite_vale_para_as_proximas_reservas(client, db, dono, quadra):
    _, headers = dono
    _editar(client, quadra["id"], headers, limite_jogadores=2)
    h = HorarioQuadra(
        quadra_id=quadra["id"],
        data=hoje_local() + timedelta(days=2),
        hora_inicio=time(9),
        hora_fim=time(10),
        status=StatusHorario.DISPONIVEL,
    )
    db.add(h)
    db.commit()
    resp = client.post(
        "/api/reservas",
        json={
            "quadra_id": quadra["id"],
            "horario_id": h.id,
            "quantidade_jogadores": 3,
            "nome": "Ana Cliente",
            "email": "ana@muzzi.test",
        },
    )
    assert resp.status_code == 422
    assert resp.json()["limite_jogadores"] == 2


# --- Permissões ------------------------------------------------------------------------------


def test_sem_login_da_401(client, quadra):
    assert client.patch(f"{QUADRAS}/{quadra['id']}", json={"nome": "X"}).status_code == 401


def test_outro_dono_nao_edita(client, login, quadra):
    _, headers = login(email="outro@muzzi.test")
    resp = _editar(client, quadra["id"], headers, nome="Invadida")
    assert resp.status_code == 403
    assert resp.json()["code"] == "ACESSO_NEGADO"
    assert client.get(f"{QUADRAS}/{quadra['id']}").json()["nome"] == quadra["nome"]


def test_administrador_nao_edita(client, login, quadra):
    """A edição é do dono da quadra (tarefa 68)."""
    _, headers = login(email="admin@muzzi.test", papel=PapelUsuario.ADMINISTRADOR)
    assert _editar(client, quadra["id"], headers, nome="X").status_code == 403


def test_quadra_inexistente_da_404(client, dono):
    _, headers = dono
    resp = _editar(client, 999999, headers, nome="X")
    assert resp.status_code == 404
    assert resp.json()["code"] == "QUADRA_NAO_ENCONTRADA"


def test_edicao_por_cookie_exige_csrf(client, criar_usuario, quadra):
    client.post("/api/auth/login", data={"username": "dono@muzzi.test", "password": SENHA_TESTE})
    resp = client.patch(f"{QUADRAS}/{quadra['id']}", json={"nome": "X"})
    assert resp.status_code == 403
    assert resp.json()["code"] == "CSRF_INVALIDO"


# --- Validações ------------------------------------------------------------------------------


@pytest.mark.parametrize(
    ("campos", "campo"),
    [
        ({"nome": ""}, "nome"),
        ({"nome": None}, "nome"),
        ({"descricao": "x" * 501}, "descricao"),
        ({"tipo_piso": "carpete"}, "tipo_piso"),
        ({"limite_jogadores": 0}, "limite_jogadores"),
        ({"preco_hora": 0}, "preco_hora"),
        ({"preco_hora": None}, "preco_hora"),
        ({"estado": "XX"}, "estado"),
        ({"cep": "123"}, "cep"),
        ({"ativa": None}, "ativa"),
        ({"dono_id": 2}, "dono_id"),
        ({"id": 5}, "id"),
    ],
)
def test_validacoes(client, dono, quadra, campos, campo):
    _, headers = dono
    resp = client.patch(f"{QUADRAS}/{quadra['id']}", json=campos, headers=headers)
    assert resp.status_code == 422, resp.text
    assert campo in {e["campo"] for e in resp.json()["erros"]}


def test_corpo_vazio_da_422(client, dono, quadra):
    _, headers = dono
    resp = client.patch(f"{QUADRAS}/{quadra['id']}", json={}, headers=headers)
    assert resp.status_code == 422
    assert "ao menos um campo" in resp.text


def test_dados_invalidos_nao_alteram_nada(client, dono, quadra):
    _, headers = dono
    _editar(client, quadra["id"], headers, nome="Válido", cep="errado")
    assert client.get(f"{QUADRAS}/{quadra['id']}").json()["nome"] == quadra["nome"]
