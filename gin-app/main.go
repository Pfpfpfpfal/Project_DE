package main

import (
    "database/sql"
    "fmt"
    "log"
    "math"
    "net/http"
    "os"
    "strconv"
    "strings"

    "github.com/gin-gonic/gin"
    _ "github.com/lib/pq"

    "github.com/go-echarts/go-echarts/v2/charts"
    "github.com/go-echarts/go-echarts/v2/components"
    "github.com/go-echarts/go-echarts/v2/opts"
)

func dsn() string {
    d := os.Getenv("GP_DSN")
    if d != "" {
        return d
    }
    return "host=localhost port=5437 user=gpadmin dbname=dwh sslmode=disable"
}

func main() {
    r := gin.Default()

    r.GET("/", func(c *gin.Context) {
        db, err := sql.Open("postgres", dsn())
        if err != nil {
            log.Println("db open error:", err)
            c.String(http.StatusInternalServerError, err.Error())
            return
        }
        defer db.Close()

        rows, err := db.Query(`
            SELECT DISTINCT client_id
            FROM marts.client_balance_daily
            ORDER BY client_id
            LIMIT 100;
        `)
        if err != nil {
            log.Println("query client_ids error:", err)
            c.String(http.StatusInternalServerError, err.Error())
            return
        }
        defer rows.Close()

        var options []string
        for rows.Next() {
            var id int64
            if err := rows.Scan(&id); err != nil {
                log.Println("scan client_id error:", err)
                c.String(http.StatusInternalServerError, err.Error())
                return
            }
            options = append(options,
                fmt.Sprintf(`<option value="%d">%d</option>`, id, id))
        }
        if err := rows.Err(); err != nil {
            log.Println("rows err:", err)
            c.String(http.StatusInternalServerError, err.Error())
            return
        }

        defaultClient := "1"

        html := `<!DOCTYPE html>
<html lang="ru">
<head>
    <meta charset="UTF-8">
    <title>Доходы и расходы клиента</title>
    <style>
        body { background: #111; color: #eee; font-family: sans-serif; }
        .container { max-width: 1200px; margin: 20px auto; }
        label { margin-right: 8px; }
        input, button { padding: 4px 8px; }
        iframe { width: 100%; height: 600px; border: none; margin-top: 16px; background: #222; }
        a { color: #4ea3ff; text-decoration: none; margin-left: 16px; }
    </style>
</head>
<body>
<div class="container">
    <h2>Доходы и расходы клиента</h2>
    <form id="client-form">
        <label for="client_id">client_id:</label>
        <input list="clients" id="client_id" name="client_id" type="number" value="` + defaultClient + `" min="1">
        <datalist id="clients">
` + strings.Join(options, "\n") + `
        </datalist>
        <button type="submit">Показать</button>
        <a href="/network" target="_blank">Граф связей клиентов</a>
    </form>

    <iframe id="chart-frame" src="/chart?client_id=` + defaultClient + `"></iframe>
</div>

<script>
document.getElementById('client-form').addEventListener('submit', function(e) {
    e.preventDefault();
    var cid = document.getElementById('client_id').value || '` + defaultClient + `';
    document.getElementById('chart-frame').src = '/chart?client_id=' + encodeURIComponent(cid);
});
</script>
</body>
</html>`

        c.Data(http.StatusOK, "text/html; charset=utf-8", []byte(html))
    })

    r.GET("/chart", func(c *gin.Context) {
        clientIDStr := c.Query("client_id")
        if clientIDStr == "" {
            clientIDStr = "1"
        }

        clientID, err := strconv.Atoi(clientIDStr)
        if err != nil {
            c.String(http.StatusBadRequest, "invalid client_id")
            return
        }

        page, err := renderClientCashflowPage(int64(clientID))
        if err != nil {
            log.Println("render error:", err)
            c.String(http.StatusInternalServerError, err.Error())
            return
        }

        c.Header("Content-Type", "text/html; charset=utf-8")
        page.Render(c.Writer)
    })

    r.GET("/network", func(c *gin.Context) {
        if c.Query("embed") == "1" {
            var filter *int64
            if cidStr := c.Query("client_id"); cidStr != "" {
                if cid, err := strconv.ParseInt(cidStr, 10, 64); err == nil {
                    filter = &cid
                } else {
                    log.Println("invalid client_id in /network (embed):", err)
                }
            }

            page, err := renderTransfersGraphPage(filter)
            if err != nil {
                log.Println("render graph error:", err)
                c.String(http.StatusInternalServerError, err.Error())
                return
            }
            c.Header("Content-Type", "text/html; charset=utf-8")
            page.Render(c.Writer)
            return
        }

        db, err := sql.Open("postgres", dsn())
        if err != nil {
            log.Println("db open error:", err)
            c.String(http.StatusInternalServerError, err.Error())
            return
        }
        defer db.Close()

        rows, err := db.Query(`
            SELECT DISTINCT client_id
            FROM (
                SELECT source_client_id AS client_id FROM marts.client_transfers_graph
                UNION
                SELECT target_client_id AS client_id FROM marts.client_transfers_graph
            ) t
            ORDER BY client_id
            LIMIT 200;
        `)
        if err != nil {
            log.Println("query client_ids for network error:", err)
            c.String(http.StatusInternalServerError, err.Error())
            return
        }
        defer rows.Close()

        var options []string
        for rows.Next() {
            var id int64
            if err := rows.Scan(&id); err != nil {
                log.Println("scan client_id error:", err)
                c.String(http.StatusInternalServerError, err.Error())
                return
            }
            options = append(options,
                fmt.Sprintf(`<option value="%d">%d</option>`, id, id))
        }
        if err := rows.Err(); err != nil {
            log.Println("rows err:", err)
            c.String(http.StatusInternalServerError, err.Error())
            return
        }

        defaultClient := ""

        html := `<!DOCTYPE html>
<html lang="ru">
<head>
    <meta charset="UTF-8">
    <title>Граф связей клиентов</title>
    <style>
        body { background: #111; color: #eee; font-family: sans-serif; }
        .container { max-width: 1200px; margin: 20px auto; }
        label { margin-right: 8px; }
        input, button { padding: 4px 8px; }
        iframe { width: 100%; height: 650px; border: none; margin-top: 16px; background: #222; }
        a { color: #4ea3ff; text-decoration: none; margin-right: 12px; }
    </style>
</head>
<body>
<div class="container">
    <h2>Граф связей клиентов</h2>
    <p>
        <a href="/">Доходы/расходы по клиенту</a>
    </p>
    <form id="network-form">
        <label for="client_id">client_id (пусто = все связи):</label>
        <input list="clients" id="client_id" name="client_id" type="number" min="1" value="` + defaultClient + `">
        <datalist id="clients">
` + strings.Join(options, "\n") + `
        </datalist>
        <button type="submit">Показать связи</button>
    </form>

    <iframe id="network-frame" src="/network?embed=1"></iframe>
</div>

<script>
document.getElementById('network-form').addEventListener('submit', function(e) {
    e.preventDefault();
    var cid = document.getElementById('client_id').value;
    var url = '/network?embed=1';
    if (cid) {
        url += '&client_id=' + encodeURIComponent(cid);
    }
    document.getElementById('network-frame').src = url;
});
</script>
</body>
</html>`

        c.Data(http.StatusOK, "text/html; charset=utf-8", []byte(html))
    })

    r.GET("/net_rolling", func(c *gin.Context) {
    if c.Query("embed") == "1" {
        clientIDStr := c.Query("client_id")
        if clientIDStr == "" {
            clientIDStr = "1"
        }
        clientID, err := strconv.ParseInt(clientIDStr, 10, 64)
        if err != nil {
            c.String(http.StatusBadRequest, "invalid client_id")
            return
        }

        page, err := renderClientNetRollingPage(clientID)
        if err != nil {
            log.Println("render net_rolling error:", err)
            c.String(http.StatusInternalServerError, err.Error())
            return
        }

        c.Header("Content-Type", "text/html; charset=utf-8")
        page.Render(c.Writer)
        return
    }

    db, err := sql.Open("postgres", dsn())
    if err != nil {
        log.Println("db open error:", err)
        c.String(http.StatusInternalServerError, err.Error())
        return
    }
    defer db.Close()

    rows, err := db.Query(`
        SELECT DISTINCT client_id
        FROM dds.clients
        ORDER BY client_id
        LIMIT 200;
    `)
    if err != nil {
        log.Println("query client_ids for net_rolling error:", err)
        c.String(http.StatusInternalServerError, err.Error())
        return
    }
    defer rows.Close()

    var options []string
    for rows.Next() {
        var id int64
        if err := rows.Scan(&id); err != nil {
            log.Println("scan client_id error:", err)
            c.String(http.StatusInternalServerError, err.Error())
            return
        }
        options = append(options,
            fmt.Sprintf(`<option value="%d">%d</option>`, id, id))
    }
    if err := rows.Err(); err != nil {
        log.Println("rows err:", err)
        c.String(http.StatusInternalServerError, err.Error())
        return
    }

    defaultClient := "1"

    html := `<!DOCTYPE html>
<html lang="ru">
<head>
    <meta charset="UTF-8">
    <title>Чистый поток и 7-дневное окно</title>
    <style>
        body { background: #111; color: #eee; font-family: sans-serif; }
        .container { max-width: 1200px; margin: 20px auto; }
        label { margin-right: 8px; }
        input, button { padding: 4px 8px; }
        iframe { width: 100%; height: 650px; border: none; margin-top: 16px; background: #222; }
        a { color: #4ea3ff; text-decoration: none; margin-right: 12px; }
    </style>
</head>
<body>
<div class="container">
    <h2>Чистый поток и 7-дневное окно</h2>
    <p>
        <a href="/">Доходы/расходы</a>
        <a href="/network">Граф связей</a>
    </p>
    <form id="net-form">
        <label for="client_id">client_id:</label>
        <input list="clients" id="client_id" name="client_id" type="number" min="1" value="` + defaultClient + `">
        <datalist id="clients">
` + strings.Join(options, "\n") + `
        </datalist>
        <button type="submit">Показать</button>
    </form>

    <iframe id="net-frame" src="/net_rolling?embed=1&client_id=` + defaultClient + `"></iframe>
</div>

<script>
document.getElementById('net-form').addEventListener('submit', function(e) {
    e.preventDefault();
    var cid = document.getElementById('client_id').value || '` + defaultClient + `';
    var url = '/net_rolling?embed=1&client_id=' + encodeURIComponent(cid);
    document.getElementById('net-frame').src = url;
});
</script>
</body>
</html>`

    c.Data(http.StatusOK, "text/html; charset=utf-8", []byte(html))
})

    log.Println("Starting Gin server on :8088")
    if err := r.Run(":8088"); err != nil {
        log.Fatal(err)
    }
}

func renderClientCashflowPage(clientID int64) (*components.Page, error) {
    db, err := sql.Open("postgres", dsn())
    if err != nil {
        return nil, err
    }
    defer db.Close()

    rows, err := db.Query(`
        SELECT
            dt::text,
            total_spent,
            total_income
        FROM marts.client_balance_daily
        WHERE client_id = $1
        ORDER BY dt;
    `, clientID)
    if err != nil {
        return nil, err
    }
    defer rows.Close()

    var dates []string
    var spentSeries []opts.LineData
    var incomeSeries []opts.LineData

    for rows.Next() {
        var dt string
        var spent, income float64
        if err := rows.Scan(&dt, &spent, &income); err != nil {
            return nil, err
        }
        dates = append(dates, dt)
        spentSeries = append(spentSeries, opts.LineData{Value: spent})
        incomeSeries = append(incomeSeries, opts.LineData{Value: income})
    }
    if err := rows.Err(); err != nil {
        return nil, err
    }

    line := charts.NewLine()
    line.SetGlobalOptions(
        charts.WithTitleOpts(opts.Title{
            Title:    "Доходы и расходы по дням",
            Subtitle: "client_id = " + strconv.FormatInt(clientID, 10),
        }),
        charts.WithLegendOpts(opts.Legend{
            Show: opts.Bool(true),
        }),
        charts.WithTooltipOpts(opts.Tooltip{
            Show:    opts.Bool(true),
            Trigger: "axis",
        }),
        charts.WithXAxisOpts(opts.XAxis{Name: "Дата"}),
        charts.WithYAxisOpts(opts.YAxis{Name: "Сумма"}),
    )

    line.SetXAxis(dates).
        AddSeries("Расход (total_spent)", spentSeries).
        AddSeries("Доход (total_income)", incomeSeries)

    page := components.NewPage()
    page.AddCharts(line)
    return page, nil
}

func renderTransfersGraphPage(filterClientID *int64) (*components.Page, error) {
    db, err := sql.Open("postgres", dsn())
    if err != nil {
        return nil, err
    }
    defer db.Close()

    var rows *sql.Rows
    if filterClientID != nil {
        rows, err = db.Query(`
            SELECT
                source_client_id,
                target_client_id,
                transfers_cnt,
                total_amount
            FROM marts.client_transfers_graph
            WHERE transfers_cnt > 0
              AND (source_client_id = $1 OR target_client_id = $1)
            ORDER BY total_amount DESC
            LIMIT 500;
        `, *filterClientID)
    } else {
        rows, err = db.Query(`
            SELECT
                source_client_id,
                target_client_id,
                transfers_cnt,
                total_amount
            FROM marts.client_transfers_graph
            WHERE transfers_cnt > 0
            ORDER BY total_amount DESC
            LIMIT 1000;
        `)
    }
    if err != nil {
        return nil, err
    }
    defer rows.Close()

    type edge struct {
        src   int64
        dst   int64
        cnt   int64
        total float64
    }

    var edges []edge
    nodeAgg := make(map[int64]float64)

    for rows.Next() {
        var srcID, dstID int64
        var cnt int64
        var total float64
        if err := rows.Scan(&srcID, &dstID, &cnt, &total); err != nil {
            return nil, err
        }
        edges = append(edges, edge{
            src:   srcID,
            dst:   dstID,
            cnt:   cnt,
            total: total,
        })
        nodeAgg[srcID] += total
        nodeAgg[dstID] += total
    }
    if err := rows.Err(); err != nil {
        return nil, err
    }

    var nodes []opts.GraphNode
    var links []opts.GraphLink

    ids := make([]int64, 0, len(nodeAgg))
    for clientID := range nodeAgg {
        ids = append(ids, clientID)
    }

    for _, clientID := range ids {
    vol := nodeAgg[clientID]
    size := float32(4.0 + math.Log1p(vol))

    nodes = append(nodes, opts.GraphNode{
        Name:       fmt.Sprintf("%d", clientID),
        Value:      float32(vol),
        SymbolSize: size,
    })
}

    for _, e := range edges {
        links = append(links, opts.GraphLink{
            Source: fmt.Sprintf("%d", e.src),
            Target: fmt.Sprintf("%d", e.dst),
            Value:  float32(e.total),
        })
    }

    log.Printf("graph nodes=%d links=%d\n", len(nodes), len(links))

    graph := charts.NewGraph()
    graph.SetGlobalOptions(
        charts.WithTitleOpts(opts.Title{
            Title:    "Граф связей клиентов",
            Subtitle: "кто кому отправлял деньги",
        }),
        charts.WithTooltipOpts(opts.Tooltip{
            Show: opts.Bool(true),
        }),
        charts.WithLegendOpts(opts.Legend{
            Show: opts.Bool(true),
        }),
    )

    graph.AddSeries(
    "transfers",
    nodes,
    links,
    charts.WithGraphChartOpts(opts.GraphChart{
        Layout: "force",
        Roam:   opts.Bool(true),
        Force: &opts.GraphForce{
            Repulsion:  120,
            EdgeLength: 50,
            Gravity:    0.1,
        },
    }),
)

    page := components.NewPage()
    page.AddCharts(graph)
    return page, nil
}

func renderClientNetRollingPage(clientID int64) (*components.Page, error) {
    db, err := sql.Open("postgres", dsn())
    if err != nil {
        return nil, err
    }
    defer db.Close()

    rows, err := db.Query(`
        SELECT
            dt::text,
            daily_net_amount,
            net_7d_avg,
            daily_txn_cnt,
            day_rank_by_net,
            day_percent_rank
        FROM marts.client_net_rolling
        WHERE client_id = $1
        ORDER BY dt;
    `, clientID)
    if err != nil {
        return nil, err
    }
    defer rows.Close()

    var dates []string
    var dailyNetSeries []opts.LineData
    var avg7dSeries []opts.LineData

    for rows.Next() {
        var dt string
        var dailyNet, avg7d float64
        var cnt int64
        var rank int
        var pr float64

        if err := rows.Scan(&dt, &dailyNet, &avg7d, &cnt, &rank, &pr); err != nil {
            return nil, err
        }
        dates = append(dates, dt)
        dailyNetSeries = append(dailyNetSeries, opts.LineData{Value: dailyNet})
        avg7dSeries = append(avg7dSeries, opts.LineData{Value: avg7d})
    }
    if err := rows.Err(); err != nil {
        return nil, err
    }

    line := charts.NewLine()
    line.SetGlobalOptions(
        charts.WithTitleOpts(opts.Title{
            Title:    "Чистый поток и 7-дневное среднее",
            Subtitle: "client_id = " + strconv.FormatInt(clientID, 10),
        }),
        charts.WithTooltipOpts(opts.Tooltip{
            Show:    opts.Bool(true),
            Trigger: "axis",
        }),
        charts.WithLegendOpts(opts.Legend{
            Show: opts.Bool(true),
        }),
        charts.WithXAxisOpts(opts.XAxis{Name: "Дата"}),
        charts.WithYAxisOpts(opts.YAxis{Name: "Сумма"}),
    )

    line.SetXAxis(dates).
        AddSeries("Дневной net", dailyNetSeries).
        AddSeries("7-дневное среднее net", avg7dSeries)

    page := components.NewPage()
    page.AddCharts(line)
    return page, nil
}