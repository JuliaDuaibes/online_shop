const mariadb = require("mariadb");
const IMAGE_CHRUNK_BYTES =64 * 1024; // 64 KB

// Create a database connection pool
const pool = mariadb.createPool({
    host: process.env.DB_HOST || "127.0.0.1",
    port: Number(process.env.DB_PORT || 3306),
    user: process.env.DB_USER || "root",
    password: process.env.DB_PASSWORD || "",
    database: process.env.DB_NAME || "online_shop",
    connectionLimit: 5
});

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
    pool,
    withTransaction
};