"""Tarefas 18 e 49 — consulta das reservas pelo cliente (pelo código) e pelo dono da quadra."""

from datetime import time, timedelta

import pytest
from sqlalchemy import select

from app.core.config import settings
from app.core.tempo import hoje_local
from app.db.base import utcnow
from app.models import HorarioQuadra, PapelUsuario, Reserva, StatusHorario, StatusReserva

HOJE = hoje_local()
DAQUI_3_DIAS = HOJE + timedelta(days=3)


@pytest.fixture
def dono(login):
    return login(email="dono@muzzi.test")


@pytest.fixture
def quadra(dono, nova_quadra):
    return nova_quadra(dono[0], nome="Quadra Central", preco_hora=80)


@pytest.fixture
def reservar(client, db):
    """Cria um horário e uma reserva pela API; devolve o código."""

    def _reservar(quadra, *, data=DAQUI_3_DIAS, inicio=10, email="ana@muzzi.test", pagar=False):
        h = HorarioQuadra(
            quadra_id=quadra.id,
            data=data,
            hora_inicio=time(inicio),
            hora_fim=time(inicio + 1),
            status=StatusHorario.DISPONIVEL,
        )
        db.add(h)
        db.commit()
        resp = client.post(
            "/api/reservas",
            json={
                "quadra_id": quadra.id,
                "horario_id": h.id,
                "quantidade_jogadores": 2,
                "nome": "Ana Cliente",
                "email": email,
                "telefone": "31999998888",
            },
        )
        assert resp.status_code == 201, resp.text
        codigo = resp.json()["codigo"]
        if pagar:
            pago = client.post(f"/api/reservas/{codigo}/pagamento", json={"metodo": "pix"})
            assert pago.status_code == 201, pago.text
        return codigo

    return _reservar


# --- Cliente: consulta pelo código -----------------------------------------------------------


def test_cliente_consulta_reserva_aguardando_pagamento(client, quadra, reservar):
    codigo = reservar(quadra)
    resp = client.get(f"/api/reservas/{codigo}")
    assert resp.status_code == 200, resp.text
    corpo = resp.json()
    assert corpo["codigo"] == codigo
    assert corpo["status"] == "aguardando_pagamento"
    assert corpo["quadra"]["nome"] == "Quadra Central"
    assert corpo["horario"]["data"] == DAQUI_3_DIAS.isoformat()
    assert corpo["cliente"] == {
        "nome": "Ana Cliente",
        "email": "ana@muzzi.test",
        "telefone": "31999998888",
    }
    assert corpo["pagamentos"] == []
    assert corpo["cancelamento"] is None
    assert corpo["cancelamento_permitido"] is True
    assert corpo["cancelamento_ate"] is None


def test_codigo_sem_diferenciar_maiusculas_e_espacos(client, quadra, reservar):
    codigo = reservar(quadra)
    assert client.get(f"/api/reservas/ {codigo.lower()} ").status_code == 200


def test_reserva_confirmada_traz_pagamentos_e_limite_para_cancelar(client, quadra, reservar):
    codigo = reservar(quadra)
    client.post(
        f"/api/reservas/{codigo}/pagamento",
        json={"metodo": "pix", "resultado_simulado": "recusado"},
    )
    client.post(f"/api/reservas/{codigo}/pagamento", json={"metodo": "cartao_credito"})

    corpo = client.get(f"/api/reservas/{codigo}").json()
    assert corpo["status"] == "confirmada"
    assert [(p["metodo"], p["status"]) for p in corpo["pagamentos"]] == [
        ("pix", "falhou"),
        ("cartao_credito", "pago"),
    ]
    assert corpo["cancelamento_permitido"] is True
    limite = DAQUI_3_DIAS - timedelta(days=1)
    assert corpo["cancelamento_ate"] == f"{limite.isoformat()}T10:00:00-03:00"


def test_limite_para_cancelar_vem_da_configuracao(client, quadra, reservar, monkeypatch):
    monkeypatch.setattr(settings, "cancelamento_antecedencia_horas", 48)
    codigo = reservar(quadra, pagar=True)
    limite = DAQUI_3_DIAS - timedelta(days=2)
    corpo = client.get(f"/api/reservas/{codigo}").json()
    assert corpo["cancelamento_ate"] == f"{limite.isoformat()}T10:00:00-03:00"


def test_confirmada_perto_do_horario_nao_pode_mais_cancelar(client, db, quadra, reservar):
    codigo = reservar(quadra, pagar=True)
    reserva = db.scalar(select(Reserva).where(Reserva.codigo == codigo))
    reserva.horario.data = HOJE + timedelta(days=1)
    reserva.horario.hora_inicio, reserva.horario.hora_fim = time(0), time(1)
    db.commit()
    corpo = client.get(f"/api/reservas/{codigo}").json()
    assert corpo["status"] == "confirmada"
    assert corpo["cancelamento_permitido"] is False


def test_reserva_cancelada_traz_o_cancelamento_e_os_estornos(client, quadra, reservar):
    codigo = reservar(quadra, pagar=True)
    client.post(
        f"/api/reservas/{codigo}/cancelamento",
        json={"motivo": "Chuva"},
    )
    corpo = client.get(f"/api/reservas/{codigo}").json()
    assert corpo["status"] == "cancelada"
    assert corpo["cancelamento_permitido"] is False
    assert corpo["cancelamento_ate"] is None
    cancelamento = corpo["cancelamento"]
    assert cancelamento["motivo"] == "Chuva"
    assert cancelamento["valor_estorno"] == 80.0
    assert [e["status"] for e in cancelamento["estornos"]] == ["processado"]
    assert [p["status"] for p in corpo["pagamentos"]] == ["estornado"]


def test_prazo_vencido_aparece_expirada_e_libera_o_horario(client, db, quadra, reservar):
    codigo = reservar(quadra)
    reserva = db.scalar(select(Reserva).where(Reserva.codigo == codigo))
    reserva.expira_em = utcnow() - timedelta(seconds=1)
    db.commit()

    corpo = client.get(f"/api/reservas/{codigo}").json()
    assert corpo["status"] == "expirada"
    assert corpo["cancelamento_permitido"] is False
    assert corpo["cancelamento"]["percentual_estorno"] == 0.0
    db.refresh(reserva.horario)
    assert reserva.horario.status == StatusHorario.DISPONIVEL


def test_codigo_inexistente_da_404(client):
    resp = client.get("/api/reservas/MZ-NAOEXISTE")
    assert resp.status_code == 404
    assert resp.json()["code"] == "RESERVA_NAO_ENCONTRADA"


def test_consulta_nao_exige_login(client, quadra, reservar):
    codigo = reservar(quadra)
    client.cookies.clear()
    assert client.get(f"/api/reservas/{codigo}").status_code == 200


# --- Dono: reservas das quadras --------------------------------------------------------------


@pytest.fixture
def cenario(db, dono, quadra, nova_quadra, login, reservar):
    """Duas quadras do dono e uma de outro dono, com reservas em datas diferentes."""
    outra_do_dono = nova_quadra(dono[0], nome="Quadra Dois")
    outro_dono, _ = login(email="outro@muzzi.test")
    de_outro = nova_quadra(outro_dono, nome="Quadra Alheia")
    codigos = {
        "depois": reservar(quadra, data=HOJE + timedelta(days=5), email="a@muzzi.test"),
        "antes": reservar(quadra, data=HOJE + timedelta(days=2), email="b@muzzi.test", pagar=True),
        "dois": reservar(outra_do_dono, data=HOJE + timedelta(days=3), email="c@muzzi.test"),
        "alheia": reservar(de_outro, data=HOJE + timedelta(days=3), email="d@muzzi.test"),
    }
    return {"quadra2": outra_do_dono, "de_outro": de_outro, "codigos": codigos}


def _codigos(resp):
    assert resp.status_code == 200, resp.text
    return [r["codigo"] for r in resp.json()["itens"]]


def test_dono_lista_todas_as_reservas_das_suas_quadras(client, dono, cenario):
    _, headers = dono
    c = cenario["codigos"]
    resp = client.get("/api/quadras/minhas/reservas", headers=headers)
    # Ordenadas pela data do horário; a reserva da quadra de outro dono não aparece.
    assert _codigos(resp) == [c["antes"], c["dois"], c["depois"]]
    corpo = resp.json()
    assert corpo["total"] == 3
    item = corpo["itens"][0]
    assert item["cliente"] == {
        "nome": "Ana Cliente",
        "email": "b@muzzi.test",
        "telefone": "31999998888",
    }
    assert item["status"] == "confirmada"
    assert item["horario"]["hora_inicio"] == "10:00"
    assert item["quadra"]["nome"] == "Quadra Central"


def test_filtro_pelo_nome_da_quadra(client, dono, cenario):
    _, headers = dono
    c = cenario["codigos"]
    url = "/api/quadras/minhas/reservas"
    assert _codigos(client.get(url, params={"nome": "central"}, headers=headers)) == [
        c["antes"],
        c["depois"],
    ]
    assert _codigos(client.get(url, params={"nome": "quadra dois"}, headers=headers)) == [c["dois"]]
    # Todas as palavras precisam aparecer; a quadra de outro dono nunca entra.
    assert _codigos(client.get(url, params={"nome": "dois central"}, headers=headers)) == []
    assert _codigos(client.get(url, params={"nome": "alheia"}, headers=headers)) == []
    assert len(_codigos(client.get(url, params={"nome": "  "}, headers=headers))) == 3


def test_nome_com_curinga_e_literal(client, dono, cenario):
    _, headers = dono
    resp = client.get("/api/quadras/minhas/reservas", params={"nome": "%"}, headers=headers)
    assert _codigos(resp) == []


def test_rota_de_reservas_por_quadra_nao_existe(client, dono, quadra):
    _, headers = dono
    resp = client.get(f"/api/quadras/{quadra.id}/reservas", headers=headers)
    assert resp.status_code in (404, 405)


def test_filtro_por_status(client, dono, cenario):
    _, headers = dono
    c = cenario["codigos"]
    url = "/api/quadras/minhas/reservas"
    assert _codigos(client.get(url, params={"status": "confirmada"}, headers=headers)) == [
        c["antes"]
    ]
    varios = client.get(
        url, params=[("status", "confirmada"), ("status", "aguardando_pagamento")], headers=headers
    )
    assert len(_codigos(varios)) == 3
    assert _codigos(client.get(url, params={"status": "cancelada"}, headers=headers)) == []


def test_filtro_por_periodo(client, dono, cenario):
    _, headers = dono
    c = cenario["codigos"]
    url = "/api/quadras/minhas/reservas"
    params = {
        "data_inicio": (HOJE + timedelta(days=3)).isoformat(),
        "data_fim": (HOJE + timedelta(days=5)).isoformat(),
    }
    assert _codigos(client.get(url, params=params, headers=headers)) == [c["dois"], c["depois"]]
    so_inicio = {"data_inicio": (HOJE + timedelta(days=4)).isoformat()}
    assert _codigos(client.get(url, params=so_inicio, headers=headers)) == [c["depois"]]


def test_periodo_invertido_da_422(client, dono, cenario):
    _, headers = dono
    resp = client.get(
        "/api/quadras/minhas/reservas",
        params={"data_inicio": "2026-12-10", "data_fim": "2026-12-01"},
        headers=headers,
    )
    assert resp.status_code == 422
    assert resp.json()["code"] == "PERIODO_INVALIDO"


def test_paginacao(client, dono, cenario):
    _, headers = dono
    c = cenario["codigos"]
    resp = client.get(
        "/api/quadras/minhas/reservas", params={"pagina": 2, "por_pagina": 2}, headers=headers
    )
    assert _codigos(resp) == [c["depois"]]
    corpo = resp.json()
    assert (corpo["total"], corpo["pagina"], corpo["total_paginas"]) == (3, 2, 2)


def test_reservas_de_todos_os_status_aparecem(client, db, dono, quadra, reservar):
    _, headers = dono
    codigo = reservar(quadra)
    reserva = db.scalar(select(Reserva).where(Reserva.codigo == codigo))
    reserva.status = StatusReserva.EXPIRADA
    db.commit()
    itens = client.get("/api/quadras/minhas/reservas", headers=headers).json()["itens"]
    assert [i["status"] for i in itens] == ["expirada"]


def test_dono_sem_reservas_recebe_lista_vazia(client, dono, quadra):
    _, headers = dono
    corpo = client.get("/api/quadras/minhas/reservas", headers=headers).json()
    assert (corpo["itens"], corpo["total"]) == ([], 0)


# --- Dono: permissões ------------------------------------------------------------------------


def test_sem_login_da_401(client):
    assert client.get("/api/quadras/minhas/reservas").status_code == 401


def test_administrador_nao_consulta(client, login, quadra):
    _, headers = login(email="admin@muzzi.test", papel=PapelUsuario.ADMINISTRADOR)
    assert client.get("/api/quadras/minhas/reservas", headers=headers).status_code == 403


def test_status_invalido_da_422(client, dono):
    _, headers = dono
    resp = client.get(
        "/api/quadras/minhas/reservas", params={"status": "pendente"}, headers=headers
    )
    assert resp.status_code == 422
