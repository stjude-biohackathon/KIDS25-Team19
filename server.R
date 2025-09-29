function(input, output, session) {
  
  session$allowReconnect(FALSE)
  
  lookupTrigger <- reactiveVal(0)
  sendTrigger <- reactiveVal(0)
  
  observeEvent(input$lookup, ignoreInit = TRUE, {
    lookupTrigger(isolate(lookupTrigger()) + 1)
  })
  
  observeEvent(input$send, ignoreInit = TRUE, {
    sendTrigger(isolate(sendTrigger()) + 1)
  })
  
  # define "pageReload" function
  pageReload <- function() {
    shinyjs::reset("sidebar")
    shinyjs::hide("send")
    shinyjs::hide("ccPI")
    shinyjs::reset("ccPI")
    shinyjs::hide("hc_invalid_plate")
    shinyjs::reset("hc_invalid_plate")
    shinyjs::hide("cage_status_update")
    shinyjs::reset("cage_status_update")
    shinyjs::reset("SRM")
    shinyjs::show("SRM")
    shinyjs::reset("lookup")
    lookupTrigger(0)
    sendTrigger(0)
    shinyjs::show("lookup")
    shinyjs::reset("template")
    shinyjs::reset("emailTemplate")
    output$core <- renderUI(NULL)
    output$requestor <- renderText(NULL)
    output$piEmail <- renderText(NULL)
    updateTinyMCE(session, 'message', 'Email text will appear here once you enter a valid SRM order number and press "Lookup SRM".')
  }
  
  observeEvent(input$reset, ignoreInit = TRUE, {
    pageReload()
  })
  
  # enable logging
  track_usage(storage_mode = store_json(path = "logs/"))
  
  `%notin%` <- Negate(`%in%`)
  
  conn0 <- dbConnect(RSQLite::SQLite(), "authControl.db")
  sjUser <- session$user
  # sjUser <- 'phall3'
  # sjUser <- 'ddarnell'
  # sjUser <- 'adudle07'
  userGet <- GET(paste("http://splpgsf02.stjude.org:5000/api/users/", sjUser, sep=''), authenticate(Sys.getenv("HC_DB_USER"), Sys.getenv("HC_DB_PASS")))
  userMeta <- content(userGet)
  #print(userMeta)
  userEmail <- userMeta$email
  userName <- userMeta$firstname
  
  userLastName <- userMeta$lastname
  userDept <- userMeta$department
  
  access <- dbGetQuery(conn0, paste0('SELECT * FROM access WHERE dept = "', userDept, '";'))
  dbDisconnect(conn0)
  srmAllowed <- access$srmService
  
  if (userDept == "Developmental Neurobiology" && userMeta$piGroup == "plummgrp") {
    userDept <- "Center for Spatial Omics"
  }
  
  userFolder <- str_replace_all(userDept, ' ', '')
  
  dir.create(file.path('www/Templates', userFolder), showWarnings = FALSE)
  initial <- list.files(file.path('www/Templates', userFolder), pattern = ".html")
  if (length(initial) == 0) {
    file.copy('www/Templates/demo.html', file.path('www/Templates', userFolder, 'zDemo.html'), overwrite = FALSE)
  }

  output$tokens <- renderText(HTML("<p>Please utilize the following 'tokens' in your template. They will be replaced with information from SRM in the actual email.</p>
                                   <p><ul><li><b>SRM Order Number:</b> SRMorderNumber</li>
                                   <li><b>SRM Service:</b> srmService</li>
                                   <li><b>Ordered by First Name:</b> requestorFirstName</li>
                                   <li><b>PI First Name:</b> piFirstName</li>
                                   <li><b>Your user's first name:</b> userFirstName</li>
                                   </ul></p>
                                   <p>Please contact <a href='MAILTO:Daniel.Darnell@stjude.org'>Daniel.Darnell@stjude.org</a> to remove existing templates for your Shared Resource.</p>"))
  
  template_files <- reactiveFileReader(2000, session,
                                       file.path('www', 'Templates', userFolder),
                                       function(path) list.files(path, pattern = "\\.html$", full.names = FALSE)
  )
  
  output$template <- renderUI({
    selectInput("emailTemplate", "Email Template", choices = template_files())
  })
  
  output$greeting <- renderText(paste0("Hello ", userName, " (", userDept, ")"))
  
  observe({
    sidebar_toggle(
      id = "sidebar",
      open = input$nav == "Email Send"
    )
    
    iv <- InputValidator$new()
    iv$add_rule("SRM", sv_required())
    iv$enable()
    
    req(
      req(iv$is_valid()), 
      isTruthy(lookupTrigger() > 0),
      isTruthy(input$emailTemplate)
      )

    apiGet <- GET(paste0("https://apis-research.stjude.org/srmapi/bbq/order/", str_replace_all(input$SRM, ' ', '')), add_headers(c('Authorization' = Sys.getenv("SRM_AUTH"), 'api-token' = Sys.getenv("SRM_API_TOKEN"))))
    
    if (status_code(apiGet) != 200) {
      shinyalert("Error!", "Invalid SRM! Page will reload when you click OK", timer = 0, type = 'error', callbackR = function(x) {pageReload()})
    }
    
    srmMeta <- content(apiGet)
    
    if (srmMeta$serviceName %notin% srmAllowed) {
      shinyalert("Error", "You are not authorized for this SRM Order Number! Contact Daniel Darnell if this is incorrect.", timer = 0, type = "error", callbackR = function(x) {pageReload()})
      req(FALSE)
    }
    
    shinyjs::show("send")
    shinyjs::show("ccPI")
    shinyjs::hide('SRM')
    shinyjs::hide('lookup')
    
    if (userDept == "Hartwell Center" && input$emailTemplate == "InvalidPlateSubmission.html") {
      shinyjs::show("hc_invalid_plate")
      shinyjs::hide("file")
    }
    
    if (userDept == "Hartwell Center" && input$emailTemplate != "InvalidPlateSubmission.html") {
      shinyjs::hide("hc_invalid_plate")
      shinyjs::show("file")
    }
    
    if (userDept == "Center for Advanced Genome Engineering") {
      cageGet <- GET("https://apis-research.stjude.org/srmapi/cageStaleData", add_headers(c('Authorization' = Sys.getenv("SRM_AUTH"), 'api-token' = Sys.getenv("SRM_API_TOKEN"))))
      cageMeta <- content(cageGet, type = "text", encoding = "UTF-8")
      cageDF <- as.data.frame(fromJSON(as.character(cageMeta)))
      cageDF$srm <- str_split_i(cageDF$destPath, pattern = '/', i = -3)
      cageDFfiltered <- dplyr::filter(cageDF, cageDF$srm == input$SRM)
      cageCellLine <- cageDFfiltered$cellLine[1]
      cageTargetGene <- cageDFfiltered$gene[1]
      cageObjective <- cageDFfiltered$objective[1]
      cageLead <- cageDFfiltered$designLead[1]
    } else {
      cageCellLine <- character(0)
      cageTargetGene <- character(0)
      cageObjective <- character(0)
      cageLead <- character(0)
    }
    
    if (userDept == "Center for Advanced Genome Engineering" && input$emailTemplate == "statusUpdate.html") {
      shinyjs::show("cage_status_update")
    }
    
    output$requestor <- renderText({
      paste("Requested by:", srmMeta$orderedBy)
    })
    
    srmMeta$requestorFirstName <- str_split_i(srmMeta$orderedBy, pattern = " ", i = 1)
    srmMeta$PIfirstName <- str_split_i(srmMeta$piName, pattern = " ", i = 1)
    
    output$piFirstName <- renderText({
      srmMeta$PIfirstName
    })
    
    requestorEmail <- srmMeta$orderedByEmail
    piEmail <- srmMeta$piEmail
    
    output$requestorEmail <- renderText({
      srmMeta$requestorEmail
    })
    output$piEmail <- renderText({
      paste("PI:", srmMeta$piName)
    })
    
    output$core <- renderText({
      srmMeta$serviceName
    })
    
    if (isTruthy(input$file)) {
      folderName <- paste0(input$SRM, "_", tools::file_path_sans_ext(input$emailTemplate), "_", format(Sys.time(), "%y%m%d"), "_", sjUser)
      folderPath <- file.path("www", folderName)
      dir.create(folderPath, showWarnings = FALSE)
      file.copy(input$file$datapath, file.path(folderPath, input$file$name), overwrite = T)
      emailAttach <- list.files(path = folderPath, recursive = FALSE, full.names = TRUE)
    } else {
      emailAttach <- c()
    }
    
    replacementPatterns <- c("requestorFirstName" = srmMeta$requestorFirstName, 
                             "piFirstName" = srmMeta$PIfirstName, 
                             "userFirstName" = userMeta$firstname, 
                             "SRMorderNumber" = srmMeta$orderNumber,
                             "srmService" = srmMeta$serviceName,
                             "cageCellLine" = cageCellLine,
                             "cageTargetGene" = cageTargetGene,
                             "cageObjective" = cageObjective,
                             "cageLead" = cageLead)
    
    emailBody <- read_html(file.path('www/Templates', userFolder, input$emailTemplate))
    emailSubject <- read.table(file.path('www/Templates', userFolder, str_replace_all(input$emailTemplate, '.html', '.subj')), header = FALSE, sep = '\n')
    emailBody <- str_replace_all(as.character(emailBody), pattern = replacementPatterns)
    emailSubject <- str_replace_all(as.character(emailSubject), pattern = replacementPatterns)
    
    if (userDept == "Hartwell Center" && input$emailTemplate == "InvalidPlateSubmission.html" && isTruthy(input$hc_invalid_plate)) {
      list_items <- paste0("<li>", input$hc_invalid_plate, "</li>", collapse = "")
      emailBody <- str_replace(as.character(emailBody), replacement = HTML(paste0("<ul>", list_items, "</ul>")), pattern = "invalidPlateReasons")
      emailAttach <- list.files(path = 'www/Templates/HartwellCenter/Images', recursive = FALSE, pattern = "GSF sample submission guidelines.pdf", full.names = TRUE)
    }
    
    if (userDept == "Hartwell Center" && input$emailTemplate == "PlateReturn.html") {
      shinyjs::hide("file")
      emailAttach <- list.files(path = 'www/Templates/HartwellCenter/Images', recursive = FALSE, pattern = "SRC.png", full.names = TRUE)
    }
    
    updateTinyMCE(session, 'message', HTML(emailBody))
    
    if(is.null(sendTrigger()) || sendTrigger()==0) return(NULL)
    req(input$emailTemplate, input$message, requestorEmail, piEmail, sendTrigger() > 0)
    shinyjs::hide(input$send)
    subject <- emailSubject
    msg <- isolate(input$message)
    smtp <- server(host = "smtp.stjude.org", port = 25)
    email <- envelope() %>%
      from(paste0(userLastName, ", ", userName, " <", userEmail, ">")) %>%
      to("Daniel.Darnell@stjude.org") %>%
      # to(requestorEmail) %>%
      # cc("Atira.Dudley@stjude.org", "Emily.Walker@stjude.org", "Daniel.Darnell@stjude.org") %>%
      reply(userEmail) %>%
      subject(subject) %>%
      html(msg)
    if (length(emailAttach)) for (a in emailAttach) email <- email %>% attachment(a)
    smtp(email)
    shinyalert("Success", "Email sent successfully!", timer = 0, type = 'success', callbackR = function(x) {pageReload()})
  })
  
  observeEvent(input$save, {
    writeLines(input$messageTemplate, file.path('www/Templates', userFolder, paste0(sjUser, "_", str_replace_all(input$templateTitle, ' ', ''), '.html')))
    writeLines(input$emailSubject, file.path('www/Templates', userFolder, paste0(sjUser, "_", str_replace_all(input$templateTitle, ' ', ''), '.subj')))
    shinyalert("Success", "Template saved successfully!", timer = 0, type = 'success')
  })
}