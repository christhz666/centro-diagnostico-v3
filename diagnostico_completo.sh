#!/bin/bash

echo "+--------------------------------------------------------+"
echo "¦       DIAGNÓSTICO COMPLETO DEL SISTEMA                ¦"
echo "+--------------------------------------------------------+"
echo ""

# 1. VERIFICAR SERVICIOS
echo "1?? ESTADO DE SERVICIOS"
echo "======================="
systemctl is-active centro-backend && echo "? Backend: ACTIVO" || echo "? Backend: INACTIVO"
systemctl is-active centro-frontend && echo "? Frontend: ACTIVO" || echo "? Frontend: INACTIVO"

# 2. VERIFICAR LOGS DEL BACKEND
echo ""
echo "2?? ÚLTIMOS LOGS DEL BACKEND"
echo "============================"
sudo journalctl -u centro-backend -n 20 --no-pager | grep -i "error\|warning\|admin\|estudio" || echo "Sin errores recientes"

# 3. PROBAR ENDPOINTS
echo ""
echo "3?? PROBANDO ENDPOINTS"
echo "======================"

# Login
TOKEN=$(curl -s -X POST http://localhost:5000/api/auth/login \
  -H "Content-Type: application/json" \
  -d '{"username":"admin","password":"admin123"}' | \
  python3 -c "import sys, json; print(json.load(sys.stdin).get('access_token', ''))" 2>/dev/null)

if [ -n "$TOKEN" ]; then
    echo "? Login exitoso"
    
    # Probar health
    echo ""
    echo "Health check:"
    curl -s http://localhost:5000/api/health | python3 -m json.tool
    
    # Probar usuarios
    echo ""
    echo "Endpoint /api/admin/usuarios:"
    RESPONSE=$(curl -s -H "Authorization: Bearer $TOKEN" http://localhost:5000/api/admin/usuarios)
    echo "$RESPONSE" | python3 -m json.tool 2>/dev/null || echo "$RESPONSE"
    
    # Probar estudios
    echo ""
    echo "Endpoint /api/estudios/:"
    RESPONSE=$(curl -s -H "Authorization: Bearer $TOKEN" http://localhost:5000/api/estudios/)
    echo "$RESPONSE" | python3 -m json.tool 2>/dev/null || echo "$RESPONSE"
    
    # Probar resultados
    echo ""
    echo "Endpoint /api/resultados/:"
    RESPONSE=$(curl -s -H "Authorization: Bearer $TOKEN" http://localhost:5000/api/resultados/)
    echo "$RESPONSE" | python3 -c "import sys, json; d=json.load(sys.stdin); print(f'Total resultados: {len(d.get(\"resultados\", []))}')" 2>/dev/null || echo "$RESPONSE"
else
    echo "? No se pudo obtener token de login"
fi

# 4. VERIFICAR BASE DE DATOS
echo ""
echo "4?? VERIFICANDO BASE DE DATOS"
echo "=============================="
PGPASSWORD='Centro2024Pass!' psql -U centro_user -d centro_diagnostico -h localhost << 'EOSQL'
-- Contar usuarios
SELECT COUNT(*) as total_usuarios FROM usuarios;

-- Contar estudios
SELECT COUNT(*) as total_estudios FROM estudios;

-- Contar resultados con datos
SELECT 
    COUNT(*) as total_resultados,
    COUNT(*) FILTER (WHERE datos_dicom IS NOT NULL) as con_datos
FROM resultados;

-- Ver blueprints registrados en run.py
\! echo ""
\! echo "Blueprints en run.py:"
\! grep -A 20 "blueprints = {" /home/opc/centro-diagnostico/backend/run.py | head -25
EOSQL

# 5. VERIFICAR ARCHIVOS DE RUTAS
echo ""
echo "5?? VERIFICANDO ARCHIVOS DE RUTAS"
echo "=================================="
for archivo in admin_usuarios estudios resultados; do
    if [ -f "backend/app/routes/${archivo}.py" ]; then
        echo "? ${archivo}.py existe"
        # Verificar que tiene bp
        if grep -q "^bp = Blueprint" "backend/app/routes/${archivo}.py"; then
            echo "   ? Tiene 'bp = Blueprint'"
        else
            echo "   ? NO tiene 'bp = Blueprint'"
        fi
    else
        echo "? ${archivo}.py NO EXISTE"
    fi
done

# 6. VERIFICAR RUTAS REGISTRADAS
echo ""
echo "6?? RUTAS REGISTRADAS EN EL SERVIDOR"
echo "====================================="
cd backend
source venv/bin/activate
python3 << 'PYEOF'
import sys
sys.path.insert(0, '/home/opc/centro-diagnostico/backend')
try:
    from run import create_app
    app = create_app()
    with app.app_context():
        admin_routes = [str(r) for r in app.url_map.iter_rules() if '/admin' in str(r)]
        estudios_routes = [str(r) for r in app.url_map.iter_rules() if '/estudios' in str(r)]
        resultados_routes = [str(r) for r in app.url_map.iter_rules() if '/resultados' in str(r)]
        
        print(f"\nRutas /api/admin/*: {len(admin_routes)}")
        for r in admin_routes[:5]:
            print(f"  {r}")
        
        print(f"\nRutas /api/estudios/*: {len(estudios_routes)}")
        for r in estudios_routes[:5]:
            print(f"  {r}")
        
        print(f"\nRutas /api/resultados/*: {len(resultados_routes)}")
        for r in resultados_routes[:5]:
            print(f"  {r}")
except Exception as e:
    print(f"? Error al cargar app: {e}")
    import traceback
    traceback.print_exc()
PYEOF
deactivate
cd ..

echo ""
echo "+--------------------------------------------------------+"
echo "¦              DIAGNÓSTICO COMPLETADO                   ¦"
echo "+--------------------------------------------------------+"
