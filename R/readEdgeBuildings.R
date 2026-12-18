#' Load an EDGE Buildings file as magclass object.
#'
#' @param subtype One of the possible subtypes, see default argument.
#'   Use \code{FloorspaceISO:2.12_highres_FS} with \code{madrat::readSource}
#'   for country floorspace. The suffix is the dataset version.
#' @param subset A string (or vector of strings) designating the scenario(s)
#' to be returned (needed in 'convertEdgeBuildings').
#' @param version Subdirectory containing EDGE_buildings.csv.
#' @param floorspaceOnly Read ISO-level floorspace and skip regional disaggregation.
#' @return magclass object
#'
#' @author Antoine Levesque, Robin Hasse
readEdgeBuildings <- function(subtype = c("FE", "Floorspace"), subset,
                              version = "2.11", floorspaceOnly = FALSE) {

  # madrat forwards only subtype and subset and uses both in the cache key.
  if (length(subtype) == 1L && startsWith(subtype, "FloorspaceISO:")) {
    version <- sub("^FloorspaceISO:", "", subtype)
    floorspaceOnly <- TRUE
    subtype <- "Floorspace"
  }
  if (missing(subtype) && floorspaceOnly) subtype <- "Floorspace"
  subtype <- match.arg(subtype)

  if (floorspaceOnly && subtype != "Floorspace") {
    stop("ISO floorspace files require subtype = 'Floorspace'.")
  }
  data <- read.csv(file.path(version, "EDGE_buildings.csv"), comment.char = "*")
  if (floorspaceOnly) {
    if (!all(grepl("^floorspace", data$variable)) || length(unique(data$region)) != 249L) {
      stop("Expected an ISO249 floorspace-only file in ", version)
    }
    if (missing(subset) || is.null(subset)) subset <- unique(data$scenario)
    if (!all(subset %in% data$scenario)) stop("Requested scenario missing in ", version)
    data <- data[data$scenario %in% subset, ]
    # Capped scenarios can have projected rows before historical rows.
    data <- data[order(data$period), ]
  }
  data <- as.magpie(data)

  if (subtype == "FE") {
    data <- mselect(data, variable = grep("(ue|fe)$", getItems(data, dim = "variable"), value = TRUE))

    # Add RCP column initialized with "none"
    rcpScens <- unique(gsub(".*_(rcp\\d_*\\d*)$", "\\1",
                            grep("_(rcp\\d_*\\d*)$", getItems(data, dim = "scenario"), value = TRUE)))
    data <- add_dimension(data, dim = 3.2, add = "rcp", nm = "none")

    # Extract RCP scenarios from the scenario column if any are present
    if (length(rcpScens) >= 1) {
      dataRcp <- do.call(mbind, lapply(rcpScens, function(rcp) {
        tmp <- mselect(data, scenario = grep(rcp, getItems(data, dim = "scenario"), value = TRUE))
        getNames(tmp, dim = "rcp") <- if (grepl("rcp\\d$", rcp)) paste0(rcp, "0") else gsub("_", "", rcp)
        getNames(tmp, dim = "scenario") <- gsub("_rcp\\d_*\\d*", "", getNames(tmp, dim = "scenario"))
        return(tmp)
      }))
      if (!all(grepl("_rcp\\d_*\\d*", getItems(data, dim = "scenario")))) {
        dataNoRcp <- mselect(data, scenario = grep("_rcp\\d_*\\d*", getItems(data, dim = "scenario"),
                                                   value = TRUE, invert = TRUE))
        data <- mbind(dataRcp, dataNoRcp)
      } else {
        data <- dataRcp
      }
    }
    getSets(data) <- c("region", "year", "scenario", "rcp", "item")
  }

  if (subtype == "Floorspace") {
    data <- mselect(data, variable = grep("^floorspace", getItems(data, dim = "variable"), value = TRUE))
    getNames(data, dim = "scenario") <- gsub("_rcp.*$", "", getNames(data, dim = "scenario"))
    getNames(data, dim = "variable") <- gsub("^floorspace_(\\w+)$", "\\1", getNames(data, dim = "variable"))
    getNames(data, dim = "variable") <- gsub("^floorspace$", "buildings", getNames(data, dim = "variable"))
    if (!floorspaceOnly) data <- collapseNames(data)
    getSets(data) <- c("region", "year", "scenario", "variable")
  }

  data
}
