# 001 • Application boundaries

Accepted · 2026-12-14

The first demo needs exact shared amounts, clear ownership and a small deployment surface. Build the business core in Java, then expose it through Spring Boot and PostgreSQL. Use a modular monolith for one transaction boundary. Isolate Python document processing behind an explicit data contract later.

A Python-only core would reduce language count but miss the Java backend objective. Starting with independently deployed business services would bring operational work before we have a validated workflow. The modular approach requires explicit boundaries and integration tests. Defer the web client, payment processing and any integration with Aegis.
