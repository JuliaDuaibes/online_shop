const { pool } = require("./database");

const {
    readOptions,
    writeOptions
} = require("./product_options");

async function test() {
    const connection = await pool.getConnection();

    try {
        await connection.beginTransaction();

        const rows = await connection.query(
            "SELECT product_id FROM product_options LIMIT 1"
        );

        if (rows.length === 0) {
            console.log("No product options found");
            return;
        }

        const productId = rows[0].product_id;

        const options = await readOptions(
            connection,
            productId
        );

        console.log("Before:", options.sizes);

        options.sizes = ["TEST"];

        await writeOptions(
            connection,
            productId,
            options
        );

        const updated = await readOptions(
            connection,
            productId
        );

        console.log("After:", updated.sizes);

    } catch (error) {
        console.log(error);
    } finally {
        await connection.rollback();
        connection.release();
        await pool.end();
    }
}

test();