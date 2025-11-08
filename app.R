# app.R
# Mapita — Playgrounds & Coffee Shops Explorer (mobile-first, bilingual)
# Requirements: shiny, leaflet, dplyr, sf, shinyjs
#
# Place optional CSVs at:
#  data/playgrounds.csv
#  data/coffee_shops.csv
#
# Column expectations (minimum): id, name, latitude, longitude
# Optional columns used in popups: address, rating, kid_enjoyment_score, parent_recharge_score

library(shiny)
library(leaflet)
library(dplyr)
library(sf)
library(shinyjs)
library(htmltools)
library(glue)

# -----------------------
# Helpers & safe loaders
# -----------------------
load_or_example <- function(path, type = c("playground", "coffee")) {
  type <- match.arg(type)
  if (file.exists(path)) {
    df <- read.csv(path, stringsAsFactors = FALSE)
    names(df) <- tolower(names(df))  # normalize
    return(df)
  } else {
    if (type == "playground") {
      return(data.frame(
        id = paste0("pg", 1:6),
        name = c("Maple Park Playground", "Oak Grove Playground", "Sunnydale Park",
                 "Riverbend Playground", "Cedar Commons", "Hilltop Park"),
        latitude = c(38.9765, 38.9823, 38.9711, 38.9650, 38.9780, 38.9900),
        longitude = c(-77.0123, -77.0205, -77.0058, -77.0000, -77.0150, -77.0250),
        address = c("123 Maple St", "456 Oak Ave", "789 Pine Rd", "10 Riverbend Rd", "77 Cedar Ave", "9 Hilltop Ln"),
        rating = c(4.5, 4.0, 4.7, 4.2, 3.9, 4.6),
        kid_enjoyment_score = c(8,7,9,7,6,8),
        parent_recharge_score = c(3,4,2,4,2,3),
        stringsAsFactors = FALSE
      ))
    } else {
      return(data.frame(
        id = paste0("c", 1:8),
        name = c("Bean There Cafe", "Roast & Relax", "Grounded", "Corner Cup",
                 "Daily Grind", "Porch Coffee", "Steam & Sip", "Latte Lane"),
        latitude = c(38.9752, 38.9819, 38.9723, 38.9680, 38.9850, 38.9760, 38.9890, 38.9730),
        longitude = c(-77.0109, -77.0221, -77.0065, -77.0050, -77.0180, -77.0130, -77.0280, -77.0020),
        address = c("789 Elm St","321 Birch St","654 Cedar Ave","14 Corner St","900 Daily Rd","22 Porch Ln","333 Steam Blvd","88 Latte Ln"),
        rating = c(4.6,4.3,4.8,4.1,4.4,4.5,4.2,4.7),
        parent_recharge_score = c(8,7,9,6,8,7,6,9),
        kid_friendly = c(TRUE, TRUE, FALSE, TRUE, FALSE, TRUE, TRUE, FALSE),
        stringsAsFactors = FALSE
      ))
    }
  }
}

# safe replace operator
`%||%` <- function(a, b) if (!is.null(a) && !is.na(a)) a else b

# -----------------------
# Load data
# -----------------------
playgrounds <- load_or_example("data/playgrounds.csv", "playground")
coffee_shops <- load_or_example("data/coffee_shops.csv", "coffee")

# sanity checks
if (!("latitude" %in% names(playgrounds) && "longitude" %in% names(playgrounds))) {
  stop("playgrounds CSV must include 'latitude' and 'longitude' columns")
}
if (!("latitude" %in% names(coffee_shops) && "longitude" %in% names(coffee_shops))) {
  stop("coffee_shops CSV must include 'latitude' and 'longitude' columns")
}

# -----------------------
# Icons (remote PNGs — replace URLs with your local files in www/ if you prefer)
# -----------------------
play_icon <- makeIcon(
  #iconUrl = "https://cdn-icons-png.flaticon.com/128/5599/5599373.png",
  iconUrl = "icons/play_icon.png",
  iconWidth = 34, iconHeight = 34,
  iconAnchorX = 17, iconAnchorY = 34
)

coffee_icon <- makeIcon(
  #iconUrl = "https://cdn-icons-png.flaticon.com/512/924/924514.png",
  iconUrl = "icons/coffee_icon.png",
  iconWidth = 34, iconHeight = 34,
  iconAnchorX = 17, iconAnchorY = 34
)

# -----------------------
# Proximity function (sf-based, returns 'to' rows with distance_m and from_id/from_name)
# -----------------------
find_nearby <- function(from_df, to_df, radius_m = 500, limit = 100) {
  if (nrow(from_df) == 0 || nrow(to_df) == 0) return(data.frame())
  # convert to sf, protect for errors
  from_sf <- tryCatch(st_as_sf(from_df, coords = c("longitude","latitude"), crs = 4326),
                      error = function(e) stop("Error converting 'from_df' to sf: ", e$message))
  to_sf <- tryCatch(st_as_sf(to_df, coords = c("longitude","latitude"), crs = 4326),
                    error = function(e) stop("Error converting 'to_df' to sf: ", e$message))
  # project for meter distances
  from_prj <- st_transform(from_sf, 3857)
  to_prj <- st_transform(to_sf, 3857)
  out_list <- lapply(seq_len(nrow(from_prj)), function(i) {
    dists <- as.numeric(st_distance(from_prj[i,], to_prj))  # meters
    within_idx <- which(dists <= radius_m)
    if (length(within_idx) == 0) return(NULL)
    found <- to_df[within_idx, , drop = FALSE]
    found$distance_m <- dists[within_idx]
    found$from_id <- from_df$id[i]
    found$from_name <- from_df$name[i]
    found
  })
  out <- do.call(rbind, out_list)
  if (is.null(out) || nrow(out) == 0) return(data.frame())
  out <- out %>% arrange(distance_m)
  if (!is.null(limit) && nrow(out) > limit) out <- out[1:limit, , drop = FALSE]
  return(out)
}

# -----------------------
# Styled bilingual popup builder
# Accepts a 1-row data.frame (or list-like) and returns a HTML string
# -----------------------
make_popup_html <- function(df_row, lang = "English", type = c("playground","coffee")) {
  type <- match.arg(type)
  # ensure df_row is a single-row list-like for safe indexing
  if (is.data.frame(df_row)) row <- df_row[1, , drop = FALSE] else row <- as.data.frame(as.list(df_row), stringsAsFactors = FALSE)
  # fields
  title <- row[["name"]] %||% ""
  addr <- if (!is.null(row[["address"]]) && nzchar(row[["address"]])) row[["address"]] else ""
  rating <- row[["rating"]] %||% NA
  kid_score <- row[["kid_enjoyment_score"]] %||% NA
  parent_score <- row[["parent_recharge_score"]] %||% NA

  # icon + accent color
  if (type == "playground") {
    emoji <- "🛝"; accent <- "#2E86DE"
  } else {
    emoji <- "☕"; accent <- "#8E44AD"
  }

  if (lang == "Español") {
    rating_label <- if (!is.na(rating)) paste0("<strong>Calificación:</strong> ", rating, "<br/>") else ""
    extra <- if (type == "playground" && !is.na(kid_score)) paste0("<strong>Disfrute (niños):</strong> ", kid_score, "<br/>") else
             if (type == "coffee" && !is.na(parent_score)) paste0("<strong>Recarga (padres):</strong> ", parent_score, "<br/>") else ""
    type_label <- if (type == "playground") "Parque infantil" else "Cafetería"
  } else {
    rating_label <- if (!is.na(rating)) paste0("<strong>Rating:</strong> ", rating, "<br/>") else ""
    extra <- if (type == "playground" && !is.na(kid_score)) paste0("<strong>Kid enjoyment:</strong> ", kid_score, "<br/>") else
             if (type == "coffee" && !is.na(parent_score)) paste0("<strong>Parent recharge:</strong> ", parent_score, "<br/>") else ""
    type_label <- if (type == "playground") "Playground" else "Coffee Shop"
  }

  html <- paste0(
    "<div style='font-family: system-ui, -apple-system, Arial, sans-serif; font-size:0.92em; width:220px;'>",
      "<div style='color:", accent, "; font-weight:700; font-size:1.03em; margin-bottom:4px;'>", emoji, " ", htmlEscape(title), "</div>",
      if (nzchar(addr)) paste0("<div style='color:#555; margin-bottom:6px;'>", htmlEscape(addr), "</div>") else "",
      "<div style='color:#333; font-size:0.9em;'>",
        "<strong>", htmlEscape(type_label), "</strong><br/>",
        rating_label,
        extra,
      "</div>",
    "</div>"
  )
  return(html)
}

# -----------------------
# UI (mobile-first)
# -----------------------
ui <- fillPage(
  useShinyjs(),
  tags$head(
    tags$style(HTML("
      html, body { height: 100%; margin: 0; }
      #map { height: 100vh !important; }
      #controlPanel {
        position: absolute; top: 10px; left: 10px; z-index: 1000;
        background: rgba(255,255,255,0.95); border-radius:10px; padding:10px;
        width:92%; max-width:360px; box-shadow: 0 2px 8px rgba(0,0,0,0.25);
      }
      #toggleBtn { position: absolute; top: 10px; right: 10px; z-index:1001; }
    ")),
    tags$link(rel = "stylesheet", href = "https://cdnjs.cloudflare.com/ajax/libs/font-awesome/6.5.0/css/all.min.css")
  ),

  leafletOutput("map", height = "100vh"),

  actionButton("toggleBtn", label = "☰", class = "btn-primary"),

  hidden(div(
    id = "controlPanel",
    fluidRow(
      column(12, selectInput("lang", label = NULL, choices = c("English","Español"), selected = "English")),
      column(12, uiOutput("mode_ui")),
      column(6, uiOutput("pick_ui")),
      column(6, numericInput("radius", label = NULL, value = 500, min = 50, step = 50)),
      column(8, numericInput("limit", label = NULL, value = 20, min = 1, max = 200)),
      column(4, actionButton("update", label = NULL, class = "btn-success", style = "width:100%;"))
    )
  ))
)

# -----------------------
# Server
# -----------------------
server <- function(input, output, session) {

  # translation helper (reactive)
  txt <- reactive({
    if (is.null(input$lang) || input$lang == "English") {
      list(
        title = "Parks & Coffee Explorer",
        mode_choices = c(
          "Find coffee shops near playgrounds" = "coffee_near_parks",
          "Find playgrounds near coffee shops" = "parks_near_coffee",
          "Click map to find nearby places" = "click_search"
        ),
        radius_label = "Distance (m):",
        limit_label = "Limit:",
        update_label = "Update",
        pick_all = "All",
        no_results = "No results found"
      )
    } else {
      list(
        title = "Explorador: Parques y Cafeterías",
        mode_choices = c(
          "Buscar cafeterías cerca de parques" = "coffee_near_parks",
          "Buscar parques cerca de cafeterías" = "parks_near_coffee",
          "Haz clic en el mapa para buscar lugares cercanos" = "click_search"
        ),
        radius_label = "Distancia (m):",
        limit_label = "Límite:",
        update_label = "Actualizar",
        pick_all = "Todos",
        no_results = "No se encontraron resultados"
      )
    }
  })

  # dynamic UI
  output$mode_ui <- renderUI({
    selectInput("mode", label = NULL, choices = txt()$mode_choices, selected = "click_search")
  })

  output$pick_ui <- renderUI({
    mode <- input$mode
    if (is.null(mode)) mode <- "click_search"
    if (mode == "coffee_near_parks") {
      choices <- c(txt()$pick_all, setNames(playgrounds$id, playgrounds$name))
      selectInput("pick_from", label = NULL, choices = choices, selected = txt()$pick_all)
    } else if (mode == "parks_near_coffee") {
      choices <- c(txt()$pick_all, setNames(coffee_shops$id, coffee_shops$name))
      selectInput("pick_from", label = NULL, choices = choices, selected = txt()$pick_all)
    } else {
      tags$div(style = "font-size:0.9em; color:#333;", if (input$lang == "Español") "Modo de clic: toque el mapa" else "Click mode: tap the map")
    }
  })

  # update control labels when lang changes
  observe({
    updateNumericInput(session, "radius", label = txt()$radius_label)
    updateNumericInput(session, "limit", label = txt()$limit_label)
    updateActionButton(session, "update", label = txt()$update_label)
  })

  # base map render
  output$map <- renderLeaflet({
    leaflet(options = leafletOptions(minZoom = 10, maxZoom = 18)) %>%
      addProviderTiles(providers$CartoDB.Positron) %>%
      fitBounds(
        lng1 = min(c(playgrounds$longitude, coffee_shops$longitude)),
        lat1 = min(c(playgrounds$latitude, coffee_shops$latitude)),
        lng2 = max(c(playgrounds$longitude, coffee_shops$longitude)),
        lat2 = max(c(playgrounds$latitude, coffee_shops$latitude))
      )
  })

  # toggle control panel
  observeEvent(input$toggleBtn, { toggle("controlPanel", anim = TRUE) })

  # perform searches when Update clicked
  observeEvent(input$update, {
    mode <- input$mode
    r_m <- as.numeric(input$radius)
    limit <- as.integer(input$limit)

    # clear previous markers/shapes
    leafletProxy("map") %>% clearMarkers() %>% clearShapes()

    if (mode == "coffee_near_parks") {
      # search coffee shops near playground(s)
      if (!is.null(input$pick_from) && input$pick_from != txt()$pick_all) {
        selected_from <- playgrounds %>% filter(id == input$pick_from)
      } else {
        selected_from <- playgrounds
      }

      nearby <- find_nearby(selected_from, coffee_shops, radius_m = r_m, limit = limit)

      # show selected playground(s)
      if (nrow(selected_from) > 0) {
        leafletProxy("map") %>%
          addMarkers(
            data = selected_from, lng = ~longitude, lat = ~latitude,
            icon = play_icon,
            popup = unname(sapply(split(selected_from, seq(nrow(selected_from))),
                                  function(r) make_popup_html(r, lang = input$lang, type = "playground")))
      )
      }

      # show nearby coffee shops
      if (nrow(nearby) > 0) {
        leafletProxy("map") %>%
          addMarkers(
            data = nearby, lng = ~longitude, lat = ~latitude,
            icon = coffee_icon,
            popup = unname(sapply(split(nearby, seq(nrow(nearby))),
                                  function(r) make_popup_html(r, lang = input$lang, type = "coffee")))
          )
      } else {
        showNotification(txt()$no_results, type = "message")
      }

    } else if (mode == "parks_near_coffee") {
      # search playgrounds near coffee shop(s)
      if (!is.null(input$pick_from) && input$pick_from != txt()$pick_all) {
        selected_from <- coffee_shops %>% filter(id == input$pick_from)
      } else {
        selected_from <- coffee_shops
      }

      nearby <- find_nearby(selected_from, playgrounds, radius_m = r_m, limit = limit)

      if (nrow(selected_from) > 0) {
        leafletProxy("map") %>%
          addMarkers(data = selected_from, lng = ~longitude, lat = ~latitude,
                     icon = coffee_icon,
                     popup = unname(sapply(split(selected_from, seq(nrow(selected_from))),
                                           function(r) make_popup_html(r, lang = input$lang, type = "coffee")))
        )
      }

      if (nrow(nearby) > 0) {
        leafletProxy("map") %>%
          addMarkers(data = nearby, lng = ~longitude, lat = ~latitude,
                     icon = play_icon,
                     popup = unname(sapply(split(nearby, seq(nrow(nearby))),
                                           function(r) make_popup_html(r, lang = input$lang, type = "playground")))
        )
      } else {
        showNotification(txt()$no_results, type = "message")
      }

    } else {
      # click_search mode: prompt user (they must tap map)
      showNotification(if (input$lang == "Español") "Toque el mapa para buscar" else "Tap the map to search", type = "message")
    }
  })

  # click handler — show both playgrounds and coffee shops near the tapped point
  observeEvent(input$map_click, {
    if (is.null(input$mode) || input$mode != "click_search") return(NULL)
    click <- input$map_click
    if (is.null(click)) return(NULL)

    # make a temporary 'from' point for the click
    click_df <- data.frame(id = "click", name = "Clicked location", longitude = click$lng, latitude = click$lat, stringsAsFactors = FALSE)
    r_m <- as.numeric(input$radius)

    nearby_parks <- find_nearby(click_df, playgrounds, radius_m = r_m, limit = input$limit)
    nearby_coffee <- find_nearby(click_df, coffee_shops, radius_m = r_m, limit = input$limit)

    leafletProxy("map") %>% clearMarkers() %>% clearShapes() %>%
      addCircles(lng = click$lng, lat = click$lat, radius = r_m, color = "blue", opacity = 0.35)

    if (nrow(nearby_parks) > 0) {
      leafletProxy("map") %>%
        addMarkers(data = nearby_parks, lng = ~longitude, lat = ~latitude, icon = play_icon,
                   popup = unname(sapply(split(nearby_parks, seq(nrow(nearby_parks))),
                                         function(r) make_popup_html(r, lang = input$lang, type = "playground"))))
    }

    if (nrow(nearby_coffee) > 0) {
      leafletProxy("map") %>%
        addMarkers(data = nearby_coffee, lng = ~longitude, lat = ~latitude, icon = coffee_icon,
                   popup = unname(sapply(split(nearby_coffee, seq(nrow(nearby_coffee))),
                                         function(r) make_popup_html(r, lang = input$lang, type = "coffee"))))
    }

    if (nrow(nearby_parks) == 0 && nrow(nearby_coffee) == 0) {
      showNotification(txt()$no_results, type = "message")
    }
  })

  # initial auto-run: show all markers with icons & popups
  observe({
    leafletProxy("map") %>% clearMarkers()
    leafletProxy("map") %>%
      addMarkers(data = playgrounds, lng = ~longitude, lat = ~latitude, icon = play_icon,
                 popup = unname(sapply(split(playgrounds, seq(nrow(playgrounds))),
                                       function(r) make_popup_html(r, lang = input$lang, type = "playground")))) %>%
      addMarkers(data = coffee_shops, lng = ~longitude, lat = ~latitude, icon = coffee_icon,
                 popup = unname(sapply(split(coffee_shops, seq(nrow(coffee_shops))),
                                       function(r) make_popup_html(r, lang = input$lang, type = "coffee"))))
  })

} # server

# -----------------------
# Run app
# -----------------------
shinyApp(ui, server)
