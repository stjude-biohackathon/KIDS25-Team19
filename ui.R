editor_opts <- 
  'promotion: false,
  plugins: "preview importcss searchreplace autolink autosave save directionality code visualblocks visualchars fullscreen image link media codesample table charmap pagebreak nonbreaking anchor insertdatetime advlist lists wordcount help charmap quickbars emoticons accordion",
  menubar: "edit view insert format tools table help",
  toolbar: "undo redo | blocks fontfamily fontsize | bold italic underline strikethrough | align numlist bullist | link image | table | lineheight outdent indent| forecolor backcolor removeformat | charmap emoticons | fullscreen preview | print | pagebreak anchor codesample",
  skin: "oxide-dark",
  content_css: "dark",
  height: 650'

shinyUI(page_navbar(
  title = "SJ Share - Do More with Shared Resources",
  id = "nav",
  theme = bs_theme(preset = 'bootstrap'),
  use_tracking(),
  nav_spacer(),
  nav_item(input_dark_mode(id = "dark_mode")),
  sidebar = sidebar(
    id = "sidebar",
    width = 350,
    useShinyjs(),
    img(src = "Shared_Resources_Hz.png", height = 75, width = 212),
    textOutput("greeting"),
    uiOutput("template"),
    textInput("SRM", "SRM:"),
    actionBttn("lookup", "Lookup SRM", color = "royal", icon = icon("magnifying-glass")),
    fileInput("file", "Choose File",
              multiple = TRUE),
    htmlOutput('core'),
    textOutput('requestor'),
    textOutput('piEmail'),
    hidden(prettySwitch(inputId = "ccPI", label = "Do you want to CC the PI?", value = FALSE, fill = TRUE, status = "success")),
    tags$br(),
    hidden(actionBttn("send", "Send Email", color = "success", icon = icon("envelope"))),
    actionBttn('reset', 'Reset', color = "danger", icon = icon("trash-can"))),
  nav_panel(
    title = "Email Send",
    hidden(selectInput(
      inputId = "hc_invalid_plate",
      label = "Select all applicable reasons below:",
      choices = c("SRM number is incorrect or missing on plate", "Samples plated row-wise not column-wise", "Wrong input plate type used", "Number of sample wells does not match SRM", "Samples skipped wells in plate", "Labeling written on disposable seal instead of plate", "Labeling written on top of plate"),
      multiple = TRUE
    )),
    hidden(selectInput(
      inputId = "cage_status_update",
      label = "Select status below:",
      choices = c("Confirmed Pool", "Initial Screen", "Delayed Initial Screen", "Delayed Clone Hand-Off"),
      multiple = FALSE
    )),
    tinyMCE('message', 'Email text will appear here once you enter a valid SRM order number and press "Lookup SRM".', editor_opts)
  ),
  nav_panel(
    title = "Template Creation",
    textInput("templateTitle", "Template Title:"),
    textInput("emailSubject", "Email Subject:"),
    htmlOutput("tokens"),
    tinyMCE('messageTemplate', 'Enter your email template text here...', editor_opts),
    column(
      width = 3,
      actionBttn("save", "Save Email Template", color = "success", icon = icon("file-export"))
    )
  )
))