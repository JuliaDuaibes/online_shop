const { createAccount } = require("./account_cli");

async function main() {

    const user = await createAccount("customer");

    if (user) {
        console.log(`Customer created: ${user.email}`);
    }
}

if (require.main === module) {
    main();
}