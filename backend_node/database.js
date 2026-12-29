const mariadb = require("mariadb");
const IMAGE_CHUNK_BYTES = 64 * 1024; // 64 KB

const port = Number(process.env.DB_PORT ?? 3306);
const configured = process.env.DB_USER && Number.isInteger(port) && port > 0 && port <= 65535;

// Keep imports and CLI validation independent of a live database.
const pool = configured ? mariadb.createPool({
    host: process.env.DB_HOST || "127.0.0.1",
    port,
    user: process.env.DB_USER,
    password: process.env.DB_PASSWORD || "",
    database: process.env.DB_NAME || "online_shop",
    charset: "utf8mb4",
    foundRows: true,
    dateStrings: true,
    connectTimeout: 5000,
    socketTimeout: 10000,
    minimumIdle: 0,
    connectionLimit: 5
}) : {
    async getConnection() {
        const error = new Error("Shop database is unavailable");
        error.status = 503;
        throw error;
    },
    async end() {}
};

// Execute database operations inside a transaction
async function withTransaction(callback) {
    const connection = await pool.getConnection();

    try {
        await connection.beginTransaction();

        const result = await callback(connection);

        await connection.commit();

        return result;

    } catch (error) {
        await connection.rollback();

        throw error;

    } finally {
        connection.release();
    }
}

// Export database functions
module.exports = {
    IMAGE_CHUNK_BYTES,
    pool,
    withTransaction
};