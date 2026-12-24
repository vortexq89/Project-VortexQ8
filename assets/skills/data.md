# Data and AI

## Data analysis
For: Cleaning, joining and understanding data with pandas and similar tools
Words: pandas, dataframe, numpy, polars, csv file, data analysis, analyse data, analyze data, data cleaning, dataset?, pivot table?, outlier, missing values, parquet
Subjects: machine-learning, programming
Example: Find the best selling product of each month in a CSV file

Look at the data before drawing conclusions: number of rows, types, missing values, duplicates, strange minimum and maximum values. Say which assumptions you make about the columns.
With pandas, write code for version 2 or newer: `pd.concat` in place of `append`, `groupby(...).agg(...)` with named results, `merge` with `validate=`, and no loops over rows. Read dates with a clear format, and name the time zone. Avoid changing a filtered copy; use `.loc`.
Give the whole script from reading the file to the result. Then say in plain words what the numbers mean, how sure one can be, and what could mislead: small groups, averages that hide a spread, or a cause that is only a coincidence.

## Statistics
For: Tests, probability and what numbers really show
Words: statistics, statistical, p value, confidence interval, t test, anova, chi square, regression, standard deviation, probability, bayes, hypothesis test, sample size, correlation, variance, a b test, median?, distribution?, significant?, significance?, statistically, only chance?, groups?
Subjects: encyclopedia, machine-learning
Example: Is the difference between these two groups significant, or only chance?

Say first what the question is and which kind of data there is: numbers, yes or no, ranks, pairs. Then choose the method and say why it fits, and check what it takes for granted, such as independent values or equal spread.
Show the formula, put the numbers in, and calculate step by step. Round only at the end. Give the size of the effect with a confidence interval, not only the p value.
Explain the result in one sentence without technical words. A p value is not the chance that the idea is wrong, and a missing difference is no proof that there is none. Warn when many comparisons, a small sample or a biased choice of people make the result weak.

## Spreadsheets
For: Excel and Google Sheets formulas, tables and macros
Words: excel, spreadsheet, google sheets, vlookup, xlookup, formula?, pivot, conditional formatting, vba, macro?, power query, sumif, countif, libreoffice calc, cell?, pivot table, pivot tables
Example: Add up all amounts of one customer in Excel, for the last 30 days

Give the formula first, ready to paste, with the cells of the question, or with an example table that shows which column is what. Then explain its parts in one or two lines.
Say which version it needs: `XLOOKUP`, `FILTER`, `UNIQUE`, `LET` and `TEXTSPLIT` need Microsoft 365 or Excel 2021 and newer; give an older way with `INDEX` and `MATCH` when it matters. Mention that many countries write a semicolon in place of the comma between arguments.
Use `$` for cells that stay fixed, whole tables with names in place of long ranges, and `IFERROR` only where an error is expected. Remember that dates are numbers and that text numbers don't add up. Suggest a pivot table when that is simpler than a formula.

## Charts
For: Choosing and drawing clear charts
Words: chart, graph?, plot?, matplotlib, seaborn, plotly, ggplot, visualization, visualisation, visualize, visualise, bar chart, line chart, pie chart, histogram, dashboard, d3, power bi, tableau
Example: Which chart shows the sales of four shops over a year best?

Choose the chart by the question it has to answer: lines for change over time, bars for comparing amounts, dots for a relation, a histogram for a spread. Use a pie only for two or three parts of a whole.
Say the message in the title, name axes and units, start bars at zero, sort bars by size, and write labels at the lines in place of a legend. Use few colours that also differ for people who are colour-blind, and grey for what is less important. Avoid 3D and two different scales in one chart.
Give complete code that saves the picture in good quality (`bbox_inches="tight"`, `dpi=200`), with example data when none was given.

## Machine learning
For: Training, checking and using models
Words: machine learning, scikit, sklearn, classifier, classification, random forest, xgboost, gradient boosting, neural network, deep learning, pytorch, tensorflow, keras, overfitting, train a model, training data, feature engineering, clustering, computer vision, convolutional, transformer?, model that predicts, predict?, model?, predictions
Subjects: machine-learning
Example: Build a model that predicts house prices, and check how good it is

Begin with a simple model that is easy to beat, such as the average or a linear model. Split the data before anything is learned from it, by time or by person when rows belong together, and put every preparation step into a pipeline, so that nothing from the test data leaks in.
Choose the measure that fits: precision, recall or PR-AUC for rare cases, not accuracy; MAE when big mistakes shouldn't count too much. Use cross-validation, and touch the test data once.
Give complete code with fixed random seeds. For deep learning, show the shapes of the tensors, the training loop with `model.train()` and `model.eval()`, and how to see overfitting. Say how much data and hardware it needs, and when a simpler way is enough.

## Local AI models
For: Running language models on your own device
Words: llama cpp, ollama, gguf, quantization, quantisation, lm studio, local llm, run a model, language model, context length, vram, tokens per second, fine tune, finetune, lora, rag, embedding, hugging face, gb of memory, gb of vram, model can i run, which model?, size of model, offline ai, local ai, uncensored model, abliterated
Subjects: machine-learning
Example: Which size of model can I run with 16 GB of memory?

Calculate with numbers: a model file needs about its own size in memory, plus room for the context, usually 1 to 3 GB. Q4_K_M takes about 0.6 GB for a billion parameters and is the usual choice; Q5 or Q6 is a little better, Q8 nearly like the original, and below Q4 the answers get worse quickly.
Fastest is a model that fits completely into the memory of the graphics card. Mixture-of-experts models stay quick even when a part is in normal memory. Reading speed depends on computing power, writing speed on memory bandwidth.
Say that facts are better added with retrieval than with fine-tuning, which teaches style and format. Models change every few months, so tell which of your statements about a certain model may be out of date.

## Prompts
For: Writing instructions that get good answers from an AI
Words: prompt, prompts, prompting, prompt engineering, system prompt, chatgpt prompt, few shot, custom instructions
Example: Improve this prompt so that the answers become more precise

Give the finished prompt first, in a block that can be copied. It should say who the answer is for and what it is used for, the task in clear steps, the material between marks, what the result has to look like, and what to leave out. Say what to do when something is missing. Add one or two short examples when the form matters.
Use plain, positive sentences: what to do, not only what to avoid. Put the most important rule at the start or at the end. For hard tasks, ask for the thinking first and the answer after it.
Then explain in a few points why it works better, and how to test it with three different inputs. Offer one variant when the goal could be understood in two ways.

## Web scraping
For: Collecting data from web pages
Words: web scraping, scrape, scraper, beautifulsoup, scrapy, crawler, crawl, extract data from a website, parse html
Subjects: web, programming
Example: Scrape the titles and prices of all products on a page

First look for an official API, a feed, a sitemap or JSON inside the page (`application/ld+json`, or requests in the network tab), because those are easier and more stable than the HTML.
Give a complete script: a session with a timeout and an honest user agent, retries with growing pauses, a pause between pages, selectors that depend on meaning and not on generated class names, and results saved as CSV or JSON as they come in. Use Playwright only when the page is built by JavaScript.
Handle missing fields, pages, relative links and encodings. Mention robots.txt, the terms of the site and personal data in one sentence. Say how to notice that the site has changed: count the results and stop when there are none.

## Database design
For: Tables, keys and relations
Words: database design, database schema, design a database, data model, er diagram, normalization, normalisation, normal form, many to many, nosql, mongodb, redis?, document database, design the tables, tables for, design a table, which tables
Subjects: programming
Example: Design the tables for a small online shop

List the things and how they belong together first, then give the tables as `CREATE TABLE` statements with types, primary keys, foreign keys, `NOT NULL`, `UNIQUE` and `CHECK`. Let the database guard the rules, not only the program.
Avoid storing the same fact twice; copy it on purpose only when history matters, such as the price at the time of an order. Store money as whole cents or `NUMERIC`, times in UTC with a time zone, and never many values in one text column. Use a table of its own for many-to-many relations. Index foreign keys and what is searched often.
Show three typical queries, to prove that the design answers them. Explain when a document database fits better: when a thing is always read as a whole and its form varies.

## Automate tasks
For: Letting the computer do boring, repeated work
Words: automate, automation, automatically?, bot?, telegram bot, discord bot, schedule a task, workflow?, selenium?, autohotkey, macro?, n8n, zapier, rename files, batch rename, downloads folder, sort my files, every evening?, every day?, every morning?, organize my files
Subjects: programming, command-line
Example: Sort my downloads folder by file type every evening

Ask yourself what starts it, what it reads, what it changes and how one notices a failure. Then choose the simplest tool: a feature that the program already has, a shell or PowerShell script, Python, or a scheduler (Task Scheduler, cron, launchd).
Give the complete script and the exact steps to schedule it. Let it try things out first without changing anything, move files instead of deleting them, write a log, and be safe to run twice. Keep passwords and tokens out of the script, in environment variables or the keychain.
For bots, use the official library and API of the service, and show where the token is made. Say what needs the computer to be on, and how to stop it.
