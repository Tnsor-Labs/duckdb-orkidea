"""Times small queries through the Orkidea driver's DB-API, the way pandas
and polars run them: a new cursor for each query.

    python bench/small_queries.py QUERIES

Connects to the lab database (lab/.lab.env) and prints one JSON object: the
median milliseconds per query of five runs, for each pattern.
"""

import json
import os
import statistics
import sys
import time

import polars as pl
from adbc_driver_orkidea import dbapi

RUNS = 5


def main() -> None:
    queries = int(sys.argv[1])
    env = os.environ
    uri = (
        f"oracle://{env['ORKIDEA_LAB_USER']}@{env['ORKIDEA_LAB_HOST']}:"
        f"{env['ORKIDEA_LAB_PORT']}/{env['ORKIDEA_LAB_SERVICE']}"
    )
    with dbapi.connect(uri, db_kwargs={"password": env["ORKIDEA_LAB_PASSWORD"]}) as conn:
        literals = iter(range(10**9))

        def same_sql(i: int) -> None:
            # The same SQL text each time, with a bind parameter.
            with conn.cursor() as cur:
                cur.execute("SELECT :1 FROM dual", [i])
                cur.fetchall()

        def new_sql(_: int) -> None:
            # SQL text the connection has not run: inline literals, f-strings.
            with conn.cursor() as cur:
                cur.execute(f"SELECT {next(literals)} FROM dual")
                cur.fetchall()

        def polars_read(_: int) -> None:
            pl.read_database(f"SELECT {next(literals)} AS n FROM dual", connection=conn)

        results = {}
        for name, query in [("same_sql", same_sql), ("new_sql", new_sql), ("polars", polars_read)]:
            for i in range(3):
                query(i)
            times = []
            for _ in range(RUNS):
                start = time.perf_counter()
                for i in range(queries):
                    query(i)
                times.append((time.perf_counter() - start) / queries * 1e3)
            results[name] = round(statistics.median(times), 2)
    print(json.dumps(results))


if __name__ == "__main__":
    main()
