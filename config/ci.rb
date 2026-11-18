# Run using bin/ci. Keep setup, migrations and tests on the isolated test DB.
ENV["RAILS_ENV"] = "test"

CI.run do
  step "Setup", "bin/setup --skip-server"
  step "Style: Ruby", "bin/rubocop"
  step "Security: Gem audit", "bin/bundler-audit check --update"
  step "Security: Importmap vulnerability audit", "bin/importmap audit"
  step "Security: Brakeman code analysis", "bin/brakeman --quiet --no-pager --exit-on-warn --exit-on-error"
  step "Integrity: Zeitwerk", "bin/rails zeitwerk:check"
  step "Integrity: Release and backup scripts", "shellcheck script/release && python3 -I -c 'import ast, sys; ast.parse(open(sys.argv[1]).read())' script/backup_bookmarks.py"
  step "Tests: Rails", "bin/rails test"
  step "Tests: Browser and mobile", "env PARALLEL_WORKERS=1 bin/rails test:system"
end
