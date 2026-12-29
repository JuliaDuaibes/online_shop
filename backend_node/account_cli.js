const readlineSync = require("readline-sync");

const {
    Credentials,
    User,
    MIN_PASSWORD_LENGTH
} = require("./schemas/auth.schemas");

const { hashPassword } = require("./auth");

const {
    withTransaction,
    pool
} = require("./database");


// Create a new user in the database
async function createUser(credentials, role) {

    if (!["admin", "customer"].includes(role)) {
        throw new Error("Invalid account role");
    }

    if (Array.from(credentials.password).length < MIN_PASSWORD_LENGTH) {

        throw new Error(
            `Use at least ${MIN_PASSWORD_LENGTH} characters for the password`
        );
    }

    const passwordHash = await hashPassword(
        credentials.password
    );

    return await withTransaction(async (connection) => {

        try {

            const result = await connection.query(
                `INSERT INTO users (
                    email,
                    password_hash,
                    role
                )
                VALUES (?, ?, ?)`,
                [
                    credentials.email,
                    passwordHash,
                    role
                ]
            );

            return User.parse({
                id: Number(result.insertId),
                email: credentials.email,
                role: role
            });

        } catch (error) {

            if (error.errno === 1062) {
                throw new Error("Email is already in use");
            }

            throw error;
        }
    });
}


// Create an account through the terminal
async function createAccount(role) {

    try {

        const args = process.argv.slice(2);

        if (args.length !== 1) {

            throw new Error(
                `Usage: node create_${role}.js <email>`
            );
        }

        const email = args[0];

        if (!process.stdin.isTTY || !process.stdout.isTTY) {

            throw new Error(
                "Run this command in a terminal with hidden password input."
            );
        }

        const password = readlineSync.question(
            `${role.charAt(0).toUpperCase() + role.slice(1)} password: `,
            {
                hideEchoBack: true,
                mask: "",
                keepWhitespace: true
            }
        );

        const confirmation = readlineSync.question(
            "Confirm password: ",
            {
                hideEchoBack: true,
                mask: "",
                keepWhitespace: true
            }
        );

        if (password !== confirmation) {

            throw new Error(
                "Passwords do not match."
            );
        }

        const result = Credentials.safeParse({
            email,
            password
        });

        if (!result.success) {

            throw new Error(
                "Enter a valid email and a password of 12–256 characters."
            );
        }

        return await createUser(result.data, role);

    } catch (error) {

        console.error(error.message);

        process.exitCode = 1;

        return null;

    } finally {

        await pool.end();
    }
}


module.exports = {
    createAccount
};