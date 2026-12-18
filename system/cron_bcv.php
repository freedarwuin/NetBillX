<?php
/**
 * cron_bcv.php
 * Genera bcv_data.json con tasas BCV y USDT opcional
 * Solo envía WhatsApp si cambia la tasa BCV
 */

ini_set('display_errors', 1);
ini_set('display_startup_errors', 1);
error_reporting(E_ALL);

include "../config.php";

$tmpFile = __DIR__ . '/bcv_data.json';

try {

    // ===============================
    // 1️⃣ Conexión DB
    // ===============================
    $dbh = new PDO(
        "mysql:host=127.0.0.1;dbname={$db_name};charset=utf8mb4",
        $db_user,
        $db_pass,
        [
            PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION,
            PDO::ATTR_DEFAULT_FETCH_MODE => PDO::FETCH_ASSOC
        ]
    );

    // ===============================
    // 2️⃣ Función para llamar API
    // ===============================
    function callAPI($url, $apiKey = null) {
        $ch = curl_init();
        $headers = ["Accept: application/json"];
        if ($apiKey !== null && $apiKey !== '') {
            $headers[] = "x-dolarvzla-key: $apiKey";
        }

        curl_setopt_array($ch, [
            CURLOPT_URL => $url,
            CURLOPT_RETURNTRANSFER => true,
            CURLOPT_TIMEOUT => 15,
            CURLOPT_HTTPHEADER => $headers
        ]);

        $response = curl_exec($ch);
        $curlError = curl_error($ch);
        $httpCode = curl_getinfo($ch, CURLINFO_HTTP_CODE);
        curl_close($ch);

        if ($response === false) {
            throw new Exception("CURL Error: " . $curlError);
        }
        if ($httpCode !== 200) {
            throw new Exception("API HTTP $httpCode");
        }

        $data = json_decode($response, true);
        if (!is_array($data)) {
            throw new Exception("Respuesta JSON inválida de la API.");
        }

        return $data;
    }

    // ===============================
    // 3️⃣ Obtener tasa BCV sin API key
    // ===============================
    $bcvCurrent = callAPI("https://ve.dolarapi.com/v1/dolares/oficial");

    if (!isset($bcvCurrent['promedio'], $bcvCurrent['fechaActualizacion']) ||
        !is_numeric($bcvCurrent['promedio']) ||
        (float)$bcvCurrent['promedio'] <= 0) {
        throw new Exception("No se pudo obtener tasa actual.");
    }

    $bcv_rate = (float)$bcvCurrent['promedio'];
    $rate_date = substr((string)$bcvCurrent['fechaActualizacion'], 0, 10);
    if (!preg_match('/^\d{4}-\d{2}-\d{2}$/', $rate_date)) {
        throw new Exception("Fecha inválida en la respuesta de DolarApi.");
    }

    // ===============================
    // 4️⃣ Cargar datos anteriores y últimos 20 días de historial
    // ===============================
    $today = date('Y-m-d');
    $from  = date('Y-m-d', strtotime('-20 days'));
    $oldData = [];
    if (file_exists($tmpFile)) {
        $decodedOldData = json_decode(file_get_contents($tmpFile), true);
        if (is_array($decodedOldData)) {
            $oldData = $decodedOldData;
        }
    }

    $bcvByDate = [];
    if (isset($oldData['bcv_history']) && is_array($oldData['bcv_history'])) {
        foreach ($oldData['bcv_history'] as $oldRow) {
            if (isset($oldRow['rate'], $oldRow['rate_date'])) {
                $oldDate = substr($oldRow['rate_date'], 0, 10);
                $bcvByDate[$oldDate] = [
                    'rate' => (float)$oldRow['rate'],
                    'eur' => isset($oldRow['eur']) ? (float)$oldRow['eur'] : null,
                    'usdt' => isset($oldRow['usdt']) ? (float)$oldRow['usdt'] : null
                ];
            }
        }
    }

    $eur_rate = null;
    try {
        $eurCurrent = callAPI("https://ve.dolarapi.com/v1/euros/oficial");
        if (isset($eurCurrent['promedio']) && is_numeric($eurCurrent['promedio']) &&
            (float)$eurCurrent['promedio'] > 0) {
            $eur_rate = (float)$eurCurrent['promedio'];
        }
    } catch (Exception $e) {
        echo "Advertencia: no se pudo obtener la tasa EUR: " . $e->getMessage() . "\n";
    }

    $usdtIndexed = [];
    $stmt = $dbh->prepare("
        SELECT value
        FROM tbl_appconfig
        WHERE setting = 'dolarvzla_api_key'
        LIMIT 1
    ");
    $stmt->execute();
    $apiKeyRow = $stmt->fetch();
    $apiKey = isset($apiKeyRow['value']) ? trim($apiKeyRow['value']) : '';

    if ($apiKey !== '') {
        try {
            $usdtList = callAPI(
                "https://api.dolarvzla.com/public/usdt/exchange-rate/list?from=$from&to=$today",
                $apiKey
            );
            foreach ($usdtList['rates'] ?? [] as $u) {
                if (!isset($u['date'], $u['average']) || !is_numeric($u['average'])) continue;
                $usdtIndexed[substr($u['date'], 0, 10)] = (float)$u['average'];
            }
        } catch (Exception $e) {
            echo "Advertencia: no se pudo actualizar USDT; se continuará con la tasa BCV: "
                . $e->getMessage() . "\n";
        }
    } else {
        echo "USDT no se actualizó: no hay API key opcional configurada.\n";
    }

    try {
        $bcvList = callAPI("https://ve.dolarapi.com/v1/historicos/dolares/oficial");
        foreach ($bcvList as $row) {
            if (!is_array($row)) continue;
            if (!isset($row['promedio'], $row['fecha']) ||
                !is_numeric($row['promedio'])) continue;
            $date = substr((string)$row['fecha'], 0, 10);
            if ($date >= $from && $date <= $today) {
                $bcvByDate[$date] = $bcvByDate[$date] ?? [
                    'rate' => (float)$row['promedio'],
                    'eur' => null,
                    'usdt' => null
                ];
                $bcvByDate[$date]['rate'] = (float)$row['promedio'];
            }
        }
    } catch (Exception $e) {
        echo "Advertencia: no se pudo obtener el histórico BCV; se conservará el existente: "
            . $e->getMessage() . "\n";
    }

    try {
        $eurList = callAPI("https://ve.dolarapi.com/v1/historicos/euros/oficial");
        foreach ($eurList as $row) {
            if (!is_array($row)) continue;
            if (!isset($row['promedio'], $row['fecha']) ||
                !is_numeric($row['promedio'])) continue;
            $date = substr((string)$row['fecha'], 0, 10);
            if ($date >= $from && $date <= $today &&
                isset($bcvByDate[$date]['rate']) && is_numeric($bcvByDate[$date]['rate'])) {
                $bcvByDate[$date]['eur'] = (float)$row['promedio'];
            }
        }
    } catch (Exception $e) {
        echo "Advertencia: no se pudo obtener el histórico EUR: " . $e->getMessage() . "\n";
    }

    $bcvByDate[$rate_date] = array_merge($bcvByDate[$rate_date] ?? [], [
        'rate' => $bcv_rate,
        'eur' => $eur_rate ?? ($bcvByDate[$rate_date]['eur'] ?? null),
        'usdt' => $usdtIndexed[$rate_date] ?? ($bcvByDate[$rate_date]['usdt'] ?? null)
    ]);

    $dates = array_keys($bcvByDate);
    rsort($dates);
    $dates = array_slice($dates, 0, 20);
    $bcv_history = [];
    foreach ($dates as $date) {
        $bcv_history[] = [
            'rate' => $bcvByDate[$date]['rate'],
            'usdt' => $usdtIndexed[$date] ?? ($bcvByDate[$date]['usdt'] ?? null),
            'eur' => $bcvByDate[$date]['eur'] ?? null,
            'rate_date' => $date
        ];
    }

    $usdt_rate = $usdtIndexed[$rate_date] ?? null;

    // ===============================
    // 5️⃣ Calcular variación respecto al día anterior
    // ===============================
    $ayer_rate = $bcv_history[1]['rate'] ?? $bcv_rate;
    $diferencia = $bcv_rate - $ayer_rate;
    $porcentaje = ($ayer_rate != 0) ? ($diferencia / $ayer_rate) * 100 : 0;

    $variacion_texto = "➖ Sin cambio";
    if ($diferencia > 0) {
        $variacion_texto = "⬆ Subió +"
            . number_format($diferencia, 4, ',', '.')
            . " Bs (" . number_format($porcentaje, 2, ',', '.') . "%)";
    } elseif ($diferencia < 0) {
        $variacion_texto = "⬇ Bajó "
            . number_format(abs($diferencia), 4, ',', '.')
            . " Bs (" . number_format(abs($porcentaje), 2, ',', '.') . "%)";
    }

    // ===============================
    // 7️⃣ Verificar si la tasa cambió
    // ===============================
    $old_rate = isset($oldData['bcv_rate']) ? (float)$oldData['bcv_rate'] : null;

    $rate_changed = ($old_rate === null || round($old_rate, 4) !== round($bcv_rate, 4));

    // ===============================
    // 8️⃣ Guardar JSON
    // ===============================
    $jsonData = json_encode([
        'bcv_rate'       => $bcv_rate,
        'usdt_rate'      => $usdt_rate,
        'eur_rate'       => $eur_rate,
        'rate_date'      => $rate_date,
        'bcv_history'    => $bcv_history,
        'variacion_texto'=> $variacion_texto,
        'variacion_valor'=> $porcentaje
    ], JSON_PRETTY_PRINT | JSON_UNESCAPED_UNICODE);
    if ($jsonData === false || file_put_contents($tmpFile, $jsonData, LOCK_EX) === false) {
        throw new Exception("No se pudo guardar bcv_data.json.");
    }

    // ===============================
    // 9️⃣ Configuración WhatsApp
    // ===============================
    $stmt = $dbh->prepare("
        SELECT setting, value
        FROM tbl_appconfig
        WHERE setting IN ('phone','country_code_phone','wa_url')
    ");
    $stmt->execute();
    $configData = $stmt->fetchAll(PDO::FETCH_KEY_PAIR);

    $phone       = preg_replace('/\D/', '', $configData['phone'] ?? '');
    $countryCode = preg_replace('/\D/', '', $configData['country_code_phone'] ?? '');
    $wa_url_template = $configData['wa_url'] ?? '';

    if (!$phone || !$countryCode || !$wa_url_template) {
        throw new Exception("Configuración WhatsApp incompleta.");
    }

    if (strpos($phone, $countryCode) !== 0) {
        if (strpos($phone, '0') === 0) {
            $phone = substr($phone, 1);
        }
        $phone = $countryCode . $phone;
    }

    $bcv_format  = number_format($bcv_rate, 4, ',', '.');
    $usdt_format = $usdt_rate ? number_format($usdt_rate, 4, ',', '.') : 'N/D';
    $eur_format  = $eur_rate ? number_format($eur_rate, 4, ',', '.') : 'N/D';

    $dateObj = new DateTime($rate_date);
    $dias = ['Sunday'=>'Domingo','Monday'=>'Lunes','Tuesday'=>'Martes','Wednesday'=>'Miércoles','Thursday'=>'Jueves','Friday'=>'Viernes','Saturday'=>'Sábado'];
    $dayName = $dias[$dateObj->format('l')];
    $fecha_ve = $dateObj->format('d/m/Y');

    // ===============================
    // 🕒 Saludo automático según hora
    // ===============================
    $horaActual = (int)date('H');
    if ($horaActual >= 5 && $horaActual <= 11) {
        $saludo = "Buenos días";
    } elseif ($horaActual >= 12 && $horaActual <= 18) {
        $saludo = "Buenas tardes";
    } else {
        $saludo = "Buenas noches";
    }

    // ===============================
    // 💬 Armar mensaje con saludo
    // ===============================
    $message = "✨ *$saludo* ✨\n\n"
             . "💱 *Actualización Tasa Oficial BCV*\n"
             . "━━━━━━━━━━━━━━━━━━\n\n"
             . "📅 Tasa para el día *$dayName $fecha_ve - 07:00 AM*\n\n"
             . "💵 *Dólar BCV:* $bcv_format Bs/USD\n"
             . "💶 *Euro BCV:* $eur_format Bs/EUR\n"
             . ($usdt_rate ? "💰 *USDT Promedio:* $usdt_format Bs/USD\n" : "")
             . "\n📊 *Variación respecto al día anterior:*\n$variacion_texto\n\n"
             . "━━━━━━━━━━━━━━━━━━\n"
             . "📡 Fuente: DolarApi.com\n"
             . "🏢 *Sistema NetBillX*\n📈 Datos y gráfica actualizados automáticamente.";

    $message_encoded = urlencode($message);
    $wa_url = str_replace(['[number]', '[text]'], [$phone, $message_encoded], $wa_url_template);

    // ===============================
    // 🔥 Enviar WhatsApp solo si cambia la tasa
    // ===============================
    if ($rate_changed) {
        $response = file_get_contents($wa_url);
        if ($response === false) {
            throw new Exception("No se pudo enviar mensaje WhatsApp.");
        }
        echo "WhatsApp enviado porque la tasa cambió\n";
    } else {
        echo "La tasa no cambió. No se envía WhatsApp.\n";
    }

} catch (Exception $e) {
    echo "Error: " . $e->getMessage() . "\n";
}
