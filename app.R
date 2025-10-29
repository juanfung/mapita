# app.R
# Playgrounds & Coffee Shops Explorer (mobile-friendly, bilingual, proximity search)
# Requirements: shiny, leaflet, dplyr, sf, shinyjs
#
# Put your real CSVs at data/playgrounds.csv and data/coffee_shops.csv
# or let the example data run.

library(shiny)
library(leaflet)
library(dplyr)
library(sf)
library(shinyjs)

# -----------------------
# Helper: safe CSV loader
# -----------------------
load_or_example <- function(path, type = c("playground", "coffee")) {
  type <- match.arg(type)
  if (file.exists(path)) {
    df <- read.csv(path, stringsAsFactors = FALSE)
    # Normalize column names we expect (lowercase)
    names(df) <- tolower(names(df))
    return(df)
  } else {
    # small example datasets (lat/lng roughly around DC)
    if (type == "playground") {
      return(data.frame(
        id = paste0("pg", 1:6),
        name = c(
          "Maple Park Playground", "Oak Grove Playground", "Sunnydale Park",
          "Riverbend Playground", "Cedar Commons", "Hilltop Park"
        ),
        latitude = c(38.9765, 38.9823, 38.9711, 38.9650, 38.9780, 38.9900),
        longitude = c(-77.0123, -77.0205, -77.0058, -77.0000, -77.0150, -77.0250),
        address = c(
          "123 Maple St", "456 Oak Ave", "789 Pine Rd",
          "10 Riverbend Rd", "77 Cedar Ave", "9 Hilltop Ln"
        ),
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
        latitude = c(38.9752, 38.9819, 38.9723, 38.9680, 38.985, 38.9760, 38.989, 38.973),
        longitude = c(-77.0109, -77.0221, -77.0065, -77.0050, -77.018, -77.013, -77.028, -77.002),
        address = c("789 Elm St", "321 Birch St", "654 Cedar Ave", "14 Corner St",
                    "900 Daily Rd", "22 Porch Ln", "333 Steam Blvd", "88 Latte Ln"),
        rating = c(4.6, 4.3, 4.8, 4.1, 4.4, 4.5, 4.2, 4.7),
        parent_recharge_score = c(8,7,9,6,8,7,6,9),
        kid_friendly = c(TRUE, TRUE, FALSE, TRUE, FALSE, TRUE, TRUE, FALSE),
        stringsAsFactors = FALSE
      ))
    }
  }
}

# -----------------------
# Load data (or example)
# -----------------------
playgrounds <- load_or_example("data/playgrounds.csv", "playground")
coffee_shops <- load_or_example("data/coffee_shops.csv", "coffee")

# Ensure columns exist (add placeholders if missing)
if (!"latitude" %in% names(playgrounds) || !"longitude" %in% names(playgrounds)) {
  stop("playgrounds CSV must include 'latitude' and 'longitude' columns")
}
if (!"latitude" %in% names(coffee_shops) || !"longitude" %in% names(coffee_shops)) {
  stop("coffee_shops CSV must include 'latitude' and 'longitude' columns")
}

# -----------------------
# Icons (use remote PNGs or add your own to www/)
# -----------------------
play_icon <- makeIcon(
  #iconUrl = "https://upload.wikimedia.org/wikipedia/commons/1/12/Haiku_OS_–_App_Playground.svg",
  iconUrl = "https://cdn-icons-png.flaticon.com/128/5599/5599373.png",
  iconWidth = 30, iconHeight = 30,
  iconAnchorX = 15, iconAnchorY = 30
)

coffee_icon <- makeIcon(
  iconUrl = "https://cdn-icons-png.flaticon.com/512/924/924514.png",
  iconWidth = 30, iconHeight = 30,
  iconAnchorX = 15, iconAnchorY = 30
)

# -----------------------
# Helper: proximity function
# -----------------------
# from_df, to_df: regular data.frames with latitude, longitude (in WGS84)
# radius_m: numeric radius in meters
# limit: max rows returned (per 'from' optionally)
find_nearby <- function(from_df, to_df, radius_m = 500, limit = 100) {
  # Guard clauses
  if (nrow(from_df) == 0 || nrow(to_df) == 0) return(data.frame())
  # create sf objects
  from_sf <- tryCatch(
    st_as_sf(from_df, coords = c("longitude", "latitude"), crs = 4326),
    error = function(e) {
      stop("Error converting 'from_df' to sf: ", e$message)
    }
  )
  to_sf <- tryCatch(
    st_as_sf(to_df, coords = c("longitude", "latitude"), crs = 4326),
    error = function(e) {
      stop("Error converting 'to_df' to sf: ", e$message)
    }
  )
  # use projected CRS for meter distances
  from_prj <- st_transform(from_sf, 3857)
  to_prj <- st_transform(to_sf, 3857)
  
  # For each 'from' row, find 'to' rows within radius_m
  out_list <- lapply(seq_len(nrow(from_prj)), function(i) {
    dists <- as.numeric(st_distance(from_prj[i,], to_prj)) # meters
    within_idx <- which(dists <= radius_m)
    if (length(within_idx) == 0) return(NULL)
    found <- to_df[within_idx, , drop = FALSE]
    found$distance_m <- dists[within_idx]
    # add which 'from' this corresponds to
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
# Helper: safe replace
# -----------------------
# safely replace missing values with fallback
`%||%` <- function(a, b) if (!is.null(a) && !is.na(a)) a else b


# -----------------------
# UI: mobile-first floating panel with bilingual toggle
# -----------------------
ui <- fillPage(
  useShinyjs(),
  tags$head(
    tags$style(HTML("
      /* Map should fill screen */
      html, body { height: 100%; margin: 0; }
      #map { height: 100vh !important; }
      /* floating control panel */
      #controlPanel {
        position: absolute;
        top: 10px;
        left: 10px;
        z-index: 1000;
        background: rgba(255,255,255,0.95);
        border-radius: 10px;
        padding: 10px;
        width: 92%;
        max-width: 360px;
        box-shadow: 0 2px 8px rgba(0,0,0,0.25);
      }
      #toggleBtn {
        position: absolute;
        top: 10px;
        right: 10px;
        z-index: 1001;
      }
    ")),
    tags$link(rel = "stylesheet", href = "https://cdnjs.cloudflare.com/ajax/libs/font-awesome/6.5.0/css/all.min.css")
  ),

  # Leaflet map
  leafletOutput("map", height = "100vh"),

  # toggle button
  actionButton("toggleBtn", label = "☰", class = "btn-primary"),

  hidden(div(
    id = "controlPanel",
    fluidRow(
      column(
        12,
        selectInput("lang", label = NULL, choices = c("English", "Español"), selected = "English")
      ),
      column(
        12,
        uiOutput("mode_ui")    # dynamic mode select (translated)
      ),
      column(
        6,
        uiOutput("pick_ui")    # optional pick specific location dropdown
      ),
      column(
        6,
        numericInput("radius", label = NULL, value = 500, min = 50, step = 50)
      ),
      column(
        8,
        numericInput("limit", label = NULL, value = 20, min = 1, max = 200)
      ),
      column(
        4,
        actionButton("update", label = NULL, class = "btn-success", style = "width:100%;")
      )
    )
  ))
)

# -----------------------
# Server
# -----------------------
server <- function(input, output, session) {

  # dictionary for translations
  txt <- reactive({
    if (input$lang == "Español") {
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
    } else {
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
    }
  })

  # dynamic UI: mode select, radius, limit, pick dropdown, update labelling
  output$mode_ui <- renderUI({
    selectInput("mode", label = NULL, choices = txt()$mode_choices, selected = "click_search")
  })
  output$pick_ui <- renderUI({
    # show a selector to pick a specific 'from' location or All
    mode <- input$mode
    if (is.null(mode)) mode <- "click_search"

    if (mode == "coffee_near_parks") {
      # 'from' is parks; allow pick of a specific playground or All
      choices <- c(txt()$pick_all, setNames(playgrounds$id, playgrounds$name))
      selectInput("pick_from", label = NULL, choices = choices, selected = txt()$pick_all)
    } else if (mode == "parks_near_coffee") {
      choices <- c(txt()$pick_all, setNames(coffee_shops$id, coffee_shops$name))
      selectInput("pick_from", label = NULL, choices = choices, selected = txt()$pick_all)
    } else {
      # click mode: no pick dropdown
      tags$div(style = "font-size: 0.9em; color: #333;", if (input$lang == "Español") "Modo de clic: toque el mapa" else "Click mode: tap the map")
    }
  })

  # update labels of numeric inputs / buttons when language changes
  observe({
    updateNumericInput(session, "radius", label = txt()$radius_label)
    updateNumericInput(session, "limit", label = txt()$limit_label)
    updateActionButton(session, "update", label = txt()$update_label)
  })

  # base map
  output$map <- renderLeaflet({
    leaflet(options = leafletOptions(minZoom = 10, maxZoom = 18)) %>%
      addProviderTiles(providers$CartoDB.Positron) %>%
      fitBounds(lng1 = min(c(playgrounds$longitude, coffee_shops$longitude)),
                lat1 = min(c(playgrounds$latitude, coffee_shops$latitude)),
                lng2 = max(c(playgrounds$longitude, coffee_shops$longitude)),
                lat2 = max(c(playgrounds$latitude, coffee_shops$latitude)))
  })

  # toggle control panel visibility
  observeEvent(input$toggleBtn, {
    toggle("controlPanel", anim = TRUE)
  })

  # dynamically add markers to map
  observe({
    # replace this with however you're currently filtering your data
    # if you have reactive versions like filtered_data(), use that instead
    playgrounds$type <- "Playground"
    coffee_shops$type <- "Coffee Shop"
    data <- bind_rows(playgrounds, coffee_shops)
    #print(table(data$type))
    
    leafletProxy("map", data = data) %>%
      clearMarkers() %>%
      addMarkers(
        lng = ~longitude,
        lat = ~latitude,
        #color = ~ifelse(type == "playground", "blue", "brown"),
        #radius = 6,
        #stroke = FALSE,
        #fillOpacity = 0.8,
        label = ~name,
        popup = "test popup"
        #popup = ~paste0(
        #  "<b>", name, "</b><br>",
        #  "<i>", type, "</i><br>",
        #  "Rating: ", rating #" (", num_reviews, " reviews)<br>", "Features: ", amenities_or_features
        #)
      )
  })

  # helper to build popup HTML bilingual
  make_popup_html <- function(df_row, lang = "English", type = c("playground", "coffee")) {
    type <- match.arg(type)
    if (lang == "Español") {
      # spanish labels
      title <- ifelse(!is.null(df_row$name), df_row$name, "")
      addr <- ifelse(!is.null(df_row$address) && df_row$address != "", paste0("<br/>", df_row$address), "")
      rating_label <- ifelse(!is.null(df_row$rating), paste0("<br/><strong>Calificación:</strong> ", df_row$rating), "")
      extra <- if (type == "playground") {
        if (!is.null(df_row$kid_enjoyment_score)) paste0("<br/><strong>Disfrute (niños):</strong> ", df_row$kid_enjoyment_score) else ""
      } else {
        if (!is.null(df_row$parent_recharge_score)) paste0("<br/><strong>Recarga (padres):</strong> ", df_row$parent_recharge_score) else ""
      }
      paste0("<strong>", title, "</strong>", addr, rating_label, extra)
    } else {
      title <- ifelse(!is.null(df_row$name), df_row$name, "")
      addr <- ifelse(!is.null(df_row$address) && df_row$address != "", paste0("<br/>", df_row$address), "")
      rating_label <- ifelse(!is.null(df_row$rating), paste0("<br/><strong>Rating:</strong> ", df_row$rating), "")
      extra <- if (type == "playground") {
        if (!is.null(df_row$kid_enjoyment_score)) paste0("<br/><strong>Kid enjoyment:</strong> ", df_row$kid_enjoyment_score) else ""
      } else {
        if (!is.null(df_row$parent_recharge_score)) paste0("<br/><strong>Parent recharge:</strong> ", df_row$parent_recharge_score) else ""
      }
      paste0("<strong>", title, "</strong>", addr, rating_label, extra)
    }
  }

  # reactive: perform search when Update button is clicked
  observeEvent(input$update, {
    mode <- input$mode
    r_m <- as.numeric(input$radius)
    limit <- as.integer(input$limit)
    leafletProxy("map") %>% clearMarkers() %>% clearShapes()

    # handle modes
    if (mode == "coffee_near_parks") {
      # 'from' = playgrounds (we search coffee near playgrounds)
      if (!is.null(input$pick_from) && input$pick_from != txt()$pick_all) {
        # user picked a specific playground id
        selected_from <- playgrounds %>% filter(id == input$pick_from)
      } else {
        selected_from <- playgrounds
      }

      nearby <- find_nearby(selected_from, coffee_shops, radius_m = r_m, limit = limit)
      # Show selected_from markers (playgrounds) and nearby coffee markers
      if (nrow(selected_from) > 0) {
        # leafletProxy("map") %>%
        #   addCircleMarkers(
        #     data = selected_from,
        #     lng = ~longitude,
        #     lat = ~latitude,
        #     color = if (mode == "coffee_near_parks") "dodgerblue" else "darkorange",
        #     radius = 7,
        #     fillOpacity = 0.8,
        #     stroke = FALSE,
        #     popup = ~paste0(
        #       "<b>", name, "</b><br>",
        #       address, "<br>",
        #       "Rating: ", rating, "<br>",
        #       "Kid Score: ", kid_enjoyment_score %||% "—", "<br>",
        #       "Parent Score: ", parent_recharge_score %||% "—"
        #     )
        #   )
        # test popup here:
          leafletProxy("map") %>%
            addMarkers(
              data = selected_from,
              lng = ~longitude,
              lat = ~latitude,
              #color = "dodgerblue",
              #radius = 7,
              popup = "Test popup"
            )
      }
      
      if (nrow(nearby) > 0) {
        # leafletProxy("map") %>%
        #   addCircleMarkers(
        #     data = nearby,
        #     lng = ~longitude,
        #     lat = ~latitude,
        #     color = if (mode == "coffee_near_parks") "darkorange" else "dodgerblue",
        #     radius = 6,
        #     fillOpacity = 0.7,
        #     stroke = FALSE,
        #     popup = ~paste0(
        #       "<b>", name, "</b><br>",
        #       address, "<br>",
        #       "Rating: ", rating, "<br>",
        #       "Kid Score: ", kid_enjoyment_score %||% "—", "<br>",
        #       "Parent Score: ", parent_recharge_score %||% "—"
        #     )
        #   )
        # test popup here:
          leafletProxy("map") %>%
            addMarkers(
              data = selected_from,
              lng = ~longitude,
              lat = ~latitude,
              #color = "dodgerblue",
              #radius = 7,
              popup = "Test popup"
            )
      } else {
        showNotification(txt()$no_results, type = "message")
      }


    } else if (mode == "parks_near_coffee") {
      # 'from' = coffee_shops (we search parks near coffee)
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
                     popup = unname(sapply(
                        split(selected_from, seq(nrow(selected_from))),
                        function(r) make_popup_html(r, lang = input$lang, type = "coffee"))
))
      }
      if (nrow(nearby) > 0) {
        leafletProxy("map") %>%
          addMarkers(data = nearby, lng = ~longitude, lat = ~latitude,
                     icon = play_icon,
                     popup = unname(sapply(
                        split(nearby, seq(nrow(nearby))),
                        function(r) make_popup_html(r, lang = input$lang, type = "playground"))
))
      } else {
        showNotification(txt()$no_results, type = "message")
      }

    } else { # click_search mode: instruct user to click map
      showNotification(if (input$lang=="Español") "Toque el mapa para buscar" else "Tap the map to search", type = "message")
    }
  })

  # click handler for click_search mode
  observeEvent(input$map_click, {
    if (is.null(input$mode) || input$mode != "click_search") return(NULL)
    click <- input$map_click
    if (is.null(click)) return(NULL)
    # convert click to sf point
    click_point <- st_sfc(st_point(c(click$lng, click$lat)), crs = 4326)
    click_df <- data.frame(id = "click", name = "Clicked location", longitude = click$lng, latitude = click$lat, stringsAsFactors = FALSE)
    # find nearby in both datasets
    r_m <- as.numeric(input$radius)
    nearby_parks <- find_nearby(click_df, playgrounds, radius_m = r_m, limit = input$limit)
    nearby_coffee <- find_nearby(click_df, coffee_shops, radius_m = r_m, limit = input$limit)

    leafletProxy("map") %>% clearMarkers() %>% clearShapes() %>%
      addCircles(lng = click$lng, lat = click$lat, radius = r_m, color = "blue", opacity = 0.35)

    if (nrow(nearby_parks) > 0) {
      leafletProxy("map") %>% addMarkers(data = nearby_parks, lng = ~longitude, lat = ~latitude, icon = play_icon,
                                         popup = unname(sapply(
                                            split(nearby_parks, seq(nrow(nearby_parks))),
                                            function(r) make_popup_html(r, lang = input$lang, type = "playground"))
))
    }
    if (nrow(nearby_coffee) > 0) {
      leafletProxy("map") %>% addMarkers(data = nearby_coffee, lng = ~longitude, lat = ~latitude, icon = coffee_icon,
                                         popup = unname(sapply(
                                            split(nearby_coffee, seq(nrow(nearby_coffee))),
                                            function(r) make_popup_html(r, lang = input$lang, type = "coffee"))
))
    }
    if (nrow(nearby_parks) == 0 && nrow(nearby_coffee) == 0) {
      showNotification(txt()$no_results, type = "message")
    }
  })

  # initial auto-run: place all markers (small sample)
  observe({
    leafletProxy("map") %>% clearMarkers()
    # show both datasets with icons
    leafletProxy("map") %>%
      addMarkers(data = playgrounds, lng = ~longitude, lat = ~latitude, icon = play_icon,
                 popup = unname(sapply(
                          split(playgrounds, seq(nrow(playgrounds))),
                          function(r) make_popup_html(r, lang = input$lang, type = "playground"))
)) %>%
      addMarkers(data = coffee_shops, lng = ~longitude, lat = ~latitude, icon = coffee_icon,
                 popup = unname(sapply(
                          split(coffee_shops, seq(nrow(coffee_shops))),
                          function(r) make_popup_html(r, lang = input$lang, type = "coffee"))
))
  })

} # server

# -----------------------
# Run app
# -----------------------
shinyApp(ui, server)
