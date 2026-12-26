# Java & Kotlin Guardrails

Use this guardrail after the user approves Java or Kotlin. Write modern JVM code (Java 17/21+ or idiomatic Kotlin) and avoid enterprise ceremony on small services.

## Sweet Spot

- Large-scale enterprise backends, financial/transactional systems, and long-lived multi-team services.
- JVM data and streaming ecosystems (Kafka, Flink, Spark) and Android backend or cross-platform JVM tooling.
- High-throughput services leveraging JVM JIT optimization, mature observability, and virtual threads (Java 21+) or structured coroutines (Kotlin).

## Skip When

- Lightweight CLIs or short-lived utilities where JVM cold-start latency and runtime distribution hurt usability (use Go or Rust).
- Memory-constrained containers (<64 MB RAM), bare-metal embedded targets, or direct C-ABI kernels (use Rust or C/C++).
- Rapid solo CRUD web prototypes where zero-ceremony frameworks ship faster (use Ruby/Rails or PHP/Laravel), unless the team is already JVM-native.

## Common AI Anti-Patterns

1. **Writing "Java-in-Kotlin" (`var` everywhere, `!!` force-unwraps, mutable POJOs, verbose builders) -> Use idiomatic Kotlin.**
   Default to `val`, non-null types with safe calls (`?.`, `?:`), `data class`, `sealed interface`/`class` for exhaustive `when` branches, named/default arguments, and expression bodies.

2. **Unstructured Kotlin concurrency (`GlobalScope.launch`, raw thread pools) -> Use structured concurrency.**
   Bind coroutine lifetimes with `coroutineScope` or `supervisorScope`, pass `CoroutineDispatcher` explicitly for testability, and offload blocking I/O to `Dispatchers.IO`.

3. **Legacy Java 8 boilerplate (manual getters/setters/equals, `instanceof` casts, raw concatenation) -> Use modern Java 17/21+.**
   Use `record` for immutable data, `sealed` hierarchies with switch pattern matching, text blocks, stdlib `java.net.http.HttpClient`, local `var` where the RHS type is obvious, and virtual threads (Java 21+) for blocking I/O concurrency.

4. **Single-implementation interfaces (`FooService` + `FooServiceImpl`) -> Use concrete classes by default.**
   Define an interface only when multiple real implementations exist or an explicit module boundary requires decoupling.

5. **Pulling Spring Boot for tiny CLIs, cron workers, or narrow HTTP services -> Match framework weight to scope.**
   Use plain JDK (`java.net.http`, `com.sun.net.httpserver`), Javalin (Java), or Ktor (Kotlin) for `Small` services; reserve Spring Boot, Quarkus, or Micronaut for `Medium`/`Large` systems that genuinely use DI, persistence, and ecosystem integrations.

6. **Misusing `Optional` as fields/parameters or swallowing exceptions (`catch (Exception e) {}`) -> Keep nullability and error handling explicit.**
   In Java, return `Optional<T>` from methods only—never store it in fields or accept it as parameters. Never swallow caught exceptions; log with structured context or wrap and rethrow domain exceptions.

7. **Blocking reactive pipelines or hiding SQL behind unmanaged lazy JPA graphs -> Keep concurrency and queries explicit.**
   Avoid `.block()` inside WebFlux or coroutines, prevent JPA N+1 fetches with explicit queries or DTO projections, or prefer jOOQ / Exposed / JDBC when SQL control matters.

## Idiomatic Layout & Minimal Tooling

```text
<project>/
├── build.gradle.kts       # Gradle Kotlin DSL (or pom.xml for Maven)
├── src/main/
│   ├── java/ (or kotlin/) # Reverse-domain package root
│   └── resources/         # Config files and SQL migrations
└── src/test/
    └── java/ (or kotlin/) # JUnit 5 unit & integration tests
```

- **Minimal tooling:** Prefer Gradle Kotlin DSL (`build.gradle.kts`) or standard Maven (`pom.xml`) with JUnit 5 and SLF4J. Skip Lombok on Java 17/21+ when `record` already covers immutable data carriers.
- **Dependency discipline:** Add database migration tools (Flyway/Liquibase) for persistent services, and avoid heavy ORM layers for read-only or simple tabular workloads.

## Compiler & Verification Loop

Run the project wrapper after edits and resolve all compilation, test, and lint failures before finishing:

```sh
# Gradle (use ./gradlew test for faster inner edit loops)
./gradlew check

# Maven
./mvnw verify
```

- Run configured formatters and linters (`./gradlew ktlintCheck detekt` for Kotlin; `./gradlew spotlessCheck` or `./mvnw checkstyle:check` for Java) when present.
- Verify the configured JDK toolchain matches the syntax used (Java 17/21+ or current Kotlin LTS).
