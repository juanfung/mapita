# ----------------------------------------------------------
# setup.R
# Script to automatically install and verify required packages
# for the Playgrounds + Coffee Shops Shiny dashboard
# ----------------------------------------------------------

required_packages <- c(
  "shiny", "shinyjs",   # Web framework
  "leaflet", # Interactive maps
  "dplyr",   # Data manipulation
  "sf"       # Spatial data handling
)

# Function to install missing packages
install_if_missing <- function(pkgs) {
  installed <- rownames(installed.packages())
  missing <- setdiff(pkgs, installed)
  
  if (length(missing) > 0) {
    message("Installing missing packages: ", paste(missing, collapse = ", "))
    install.packages(missing)
  } else {
    message("✅ All required packages already installed.")
  }
}

# Install packages
install_if_missing(required_packages)

# Load them to confirm everything works
for (pkg in required_packages) {
  suppressPackageStartupMessages(library(pkg, character.only = TRUE))
}

message("✅ Setup complete! You can now run your Shiny app with:")
message("   shiny::runApp('path/to/your/app')")
